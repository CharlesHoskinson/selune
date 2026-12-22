//! Safe, zero-`unsafe`-surface RAII Rust bindings for Silverfire v1.0 (`libsilverfire`).
//!
//! Safety architecture (per the Silverfire v1.0 C11 FFI contract):
//! - `libsilverfire` is a C11 client transport layer that owns internal `pthread_mutex_t`
//!   synchronization and executes all MoonBit verification inside isolated `posix_spawn+exec`
//!   `selune-mcw` worker processes. No MoonBit RC heap exists in the Rust host process.
//! - Therefore `Context` and `MtPool` are soundly `Send + Sync` for concurrent calls from
//!   `std::thread` or Tokio blocking pools.
//! - `MtPool` holds an `Arc<ContextInner>` so `sf_mt_pool_close` is guaranteed to finish
//!   before `sf_context_close` is ever invoked.

use std::ffi::{CStr, CString};
use std::fmt;
use std::mem::size_of;
use std::path::Path;
use std::ptr;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

use silverfire_sys as sys;
mod adapter;
pub use adapter::Silverfire;

pub use sys::{
    SF_ABI_MAJOR, SF_ABI_MINOR, SF_ABI_VERSION, SF_CAP_CUSTODY_SIGN, SF_CAP_ECDSA_VERIFY,
    SF_CAP_MT_POOL, SF_CAP_PROVISIONED_HMAC, SF_CAP_SHA256, SF_CIP49_PUBKEY_LEN, SF_CIP49_SIG_LEN,
    SF_DEFAULT_CHUNK_SIZE, SF_DEFAULT_DEADLINE_MS, SF_DIGEST_LEN, SF_MAX_BATCH_ITEMS,
    SF_MAX_CHUNK_SIZE, SF_MAX_FRAME_BYTES, SF_MAX_WORKERS,
};

/// Transport / lifecycle errors returned by the Silverfire C11 ABI (`sf_status_t`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    BadAbi,
    BadArg,
    BufferTooSmall,
    Closed,
    DeadlineExceeded,
    WorkerFault,
    Unsupported,
    SpawnFailed,
    HandshakeMismatch,
    Cancelled,
    Forked,
    UnknownStatus(i32),
    InvalidOutcomeCode(i32),
}

impl Error {
    pub fn from_status(status: sys::sf_status_t) -> Result<(), Self> {
        match status {
            sys::SF_OK => Ok(()),
            sys::SF_ERR_BAD_ABI => Err(Self::BadAbi),
            sys::SF_ERR_BAD_ARG => Err(Self::BadArg),
            sys::SF_ERR_BUFFER_TOO_SMALL => Err(Self::BufferTooSmall),
            sys::SF_ERR_CLOSED => Err(Self::Closed),
            sys::SF_ERR_DEADLINE => Err(Self::DeadlineExceeded),
            sys::SF_ERR_WORKER_FAULT => Err(Self::WorkerFault),
            sys::SF_ERR_UNSUPPORTED => Err(Self::Unsupported),
            sys::SF_ERR_SPAWN_FAILED => Err(Self::SpawnFailed),
            sys::SF_ERR_HANDSHAKE_MISMATCH => Err(Self::HandshakeMismatch),
            sys::SF_ERR_CANCELLED => Err(Self::Cancelled),
            sys::SF_ERR_FORKED => Err(Self::Forked),
            other => Err(Self::UnknownStatus(other)),
        }
    }
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::BadAbi => write!(f, "Silverfire ABI version or layout mismatch"),
            Self::BadArg => write!(f, "invalid argument passed to Silverfire C ABI"),
            Self::BufferTooSmall => write!(f, "caller output buffer too small"),
            Self::Closed => write!(f, "Silverfire handle is already closed"),
            Self::DeadlineExceeded => write!(f, "Silverfire batch deadline exceeded"),
            Self::WorkerFault => write!(f, "Silverfire isolated worker process faulted"),
            Self::Unsupported => write!(f, "requested Silverfire capability is unsupported"),
            Self::SpawnFailed => write!(f, "failed to spawn selune-mcw worker process"),
            Self::HandshakeMismatch => write!(f, "worker READY handshake digest mismatch"),
            Self::Cancelled => write!(f, "Silverfire batch cancelled"),
            Self::Forked => write!(f, "Silverfire context cannot be reused after fork"),
            Self::UnknownStatus(c) => write!(f, "unknown Silverfire status code {c}"),
            Self::InvalidOutcomeCode(c) => write!(f, "invalid sf_verify_outcome_t code {c}"),
        }
    }
}

impl std::error::Error for Error {}

/// Typed per-item verification outcome (`sf_verify_outcome_t`).
/// Strictly preserves Cardano CIP-49 malformed-input vs well-formed invalid-signature distinction.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VerifyOutcome {
    Valid,
    InvalidSignature,
    MalformedInput,
}

impl VerifyOutcome {
    pub fn is_valid(self) -> bool {
        matches!(self, Self::Valid)
    }

    fn from_raw(raw: sys::sf_verify_outcome_t) -> Result<Self, Error> {
        match raw {
            sys::SF_VERIFY_VALID => Ok(Self::Valid),
            sys::SF_VERIFY_INVALID_SIGNATURE => Ok(Self::InvalidSignature),
            sys::SF_VERIFY_MALFORMED_INPUT => Ok(Self::MalformedInput),
            other => Err(Error::InvalidOutcomeCode(other)),
        }
    }
}

/// Cryptographic verification profile (`sf_profile_t`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum Profile {
    Secp256k1Cip49 = sys::SF_PROFILE_SECP256K1_CIP49,
    Secp256k1BitcoinDer = sys::SF_PROFILE_SECP256K1_BITCOIN_DER,
    P256Der = sys::SF_PROFILE_P256_DER,
}

/// Effective runtime capability bitmask returned by `sf_capabilities`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Capabilities(pub u64);

impl Capabilities {
    pub const fn has(self, flag: u64) -> bool {
        (self.0 & flag) != 0
    }

    pub const fn has_sha256(self) -> bool {
        self.has(SF_CAP_SHA256)
    }

    pub const fn has_ecdsa_verify(self) -> bool {
        self.has(SF_CAP_ECDSA_VERIFY)
    }

    pub const fn has_mt_pool(self) -> bool {
        self.has(SF_CAP_MT_POOL)
    }

    pub const fn has_custody_sign(self) -> bool {
        self.has(SF_CAP_CUSTODY_SIGN)
    }

    pub const fn has_provisioned_hmac(self) -> bool {
        self.has(SF_CAP_PROVISIONED_HMAC)
    }
}

/// Configuration for opening a thread-safe Silverfire `Context`.
#[derive(Clone, Debug)]
pub struct ContextConfig {
    pub worker_bin_path: String,
    pub flags: u32,
    pub default_deadline_ms: u32,
    pub max_frame_bytes: u32,
    pub expected_build_digest: [u8; 32],
    pub expected_table_digest: [u8; 32],
}

impl ContextConfig {
    pub fn new(worker_bin_path: impl AsRef<Path>) -> Result<Self, Error> {
        let s = worker_bin_path
            .as_ref()
            .to_str()
            .ok_or(Error::BadArg)?
            .to_owned();
        if s.is_empty() {
            return Err(Error::BadArg);
        }
        Ok(Self {
            worker_bin_path: s,
            flags: 0,
            default_deadline_ms: SF_DEFAULT_DEADLINE_MS,
            max_frame_bytes: SF_MAX_FRAME_BYTES,
            expected_build_digest: [0u8; 32],
            expected_table_digest: [0u8; 32],
        })
    }
}

/// Build and handshake metadata returned by `Context::build_info`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BuildInfo {
    pub abi_version: u32,
    pub capabilities: Capabilities,
    pub build_digest: [u8; 32],
    pub table_digest: [u8; 32],
    pub version: String,
    pub target: String,
    pub protocol: String,
}

/// Configuration for opening an `MtPool`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MtPoolLimits {
    pub workers: u32,
    pub chunk_size: u32,
    pub deadline_ms: u32,
    pub flags: u32,
}

impl MtPoolLimits {
    pub const fn new(workers: u32) -> Self {
        Self {
            workers,
            chunk_size: SF_DEFAULT_CHUNK_SIZE,
            deadline_ms: SF_DEFAULT_DEADLINE_MS,
            flags: 0,
        }
    }
}

/// Borrowed verification item for `MtPool::verify_batch`.
#[derive(Clone, Copy, Debug)]
pub struct MtVerifyItem<'a> {
    pub profile: Profile,
    pub pubkey: &'a [u8],
    pub input: &'a [u8],
    pub signature: &'a [u8],
}

/// W-invariant batch verification receipt returned by `MtPool::verify_batch`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MtBatchReceipt {
    pub batch_id: u64,
    pub epoch: u64,
    pub workers_used: u32,
    pub chunk_size: u32,
    pub item_count: u32,
    pub first_error_slot: Option<u32>,
    pub canonical_digest: [u8; 32],
}

fn bytes_view(slice: &[u8]) -> sys::sf_bytes_view_t {
    sys::sf_bytes_view_t {
        data: if slice.is_empty() {
            ptr::null()
        } else {
            slice.as_ptr()
        },
        len: slice.len(),
    }
}

fn c_char_buf_to_string(buf: &[std::ffi::c_char]) -> String {
    let bytes: &[u8] = unsafe { std::slice::from_raw_parts(buf.as_ptr().cast::<u8>(), buf.len()) };
    let nul_pos = bytes.iter().position(|&b| b == 0).unwrap_or(bytes.len());
    if nul_pos < bytes.len() {
        CStr::from_bytes_with_nul(&bytes[..=nul_pos])
            .ok()
            .and_then(|c| c.to_str().ok())
            .unwrap_or("")
            .to_owned()
    } else {
        String::from_utf8_lossy(bytes).into_owned()
    }
}

/// Query the linked `libsilverfire` runtime ABI version (`sf_abi_version`).
pub fn runtime_abi_version() -> u32 {
    unsafe { sys::sf_abi_version() }
}

/// Verify compiled Rust struct sizes & alignments match `libsilverfire` at runtime.
pub fn verify_abi_layout() -> Result<(), Error> {
    let layout = sys::sf_abi_layout_local();
    let status = unsafe { sys::sf_abi_layout_check(&layout) };
    Error::from_status(status)
}

struct ContextInner {
    raw: *mut sys::sf_context_t,
    closed: AtomicBool,
}

// SAFETY: `libsilverfire` serializes context transport access via its internal
// `pthread_mutex_t` and keeps all MoonBit execution isolated in external worker processes.
unsafe impl Send for ContextInner {}
unsafe impl Sync for ContextInner {}

impl ContextInner {
    fn close_once(&self) -> Result<(), Error> {
        if self.closed.swap(true, Ordering::AcqRel) {
            return Err(Error::Closed);
        }
        let status = unsafe { sys::sf_context_close(self.raw) };
        Error::from_status(status)
    }

    fn ensure_open(&self) -> Result<*mut sys::sf_context_t, Error> {
        if self.closed.load(Ordering::Acquire) {
            return Err(Error::Closed);
        }
        Ok(self.raw)
    }
}

impl Drop for ContextInner {
    fn drop(&mut self) {
        let _ = self.close_once();
    }
}

/// Safe RAII handle to a thread-safe Silverfire verification client (`sf_context_t`).
pub struct Context {
    inner: Arc<ContextInner>,
}

impl Context {
    /// Open a new Silverfire context after verifying both ABI version and struct layout.
    pub fn open(cfg: &ContextConfig) -> Result<Self, Error> {
        if runtime_abi_version() != SF_ABI_VERSION {
            return Err(Error::BadAbi);
        }
        verify_abi_layout()?;

        let c_path = CString::new(cfg.worker_bin_path.as_str()).map_err(|_| Error::BadArg)?;
        let raw_cfg = sys::sf_context_config_t {
            struct_size: size_of::<sys::sf_context_config_t>() as u32,
            abi_version: SF_ABI_VERSION,
            flags: cfg.flags,
            default_deadline_ms: cfg.default_deadline_ms,
            max_frame_bytes: cfg.max_frame_bytes,
            reserved0: 0,
            worker_bin_path: c_path.as_ptr(),
            expected_build_digest: cfg.expected_build_digest,
            expected_table_digest: cfg.expected_table_digest,
        };
        let mut raw_ctx: *mut sys::sf_context_t = ptr::null_mut();
        let status = unsafe { sys::sf_context_open(&raw_cfg, &mut raw_ctx) };
        Error::from_status(status)?;
        if raw_ctx.is_null() {
            return Err(Error::SpawnFailed);
        }
        Ok(Self {
            inner: Arc::new(ContextInner {
                raw: raw_ctx,
                closed: AtomicBool::new(false),
            }),
        })
    }

    pub fn capabilities(&self) -> Result<Capabilities, Error> {
        let raw = self.inner.ensure_open()?;
        let mut bits: u64 = 0;
        let status = unsafe { sys::sf_capabilities(raw, &mut bits) };
        Error::from_status(status)?;
        Ok(Capabilities(bits))
    }

    pub fn build_info(&self) -> Result<BuildInfo, Error> {
        let raw = self.inner.ensure_open()?;
        let mut info = sys::sf_build_info_t {
            struct_size: size_of::<sys::sf_build_info_t>() as u32,
            abi_version: SF_ABI_VERSION,
            capabilities: 0,
            build_digest: [0u8; 32],
            table_digest: [0u8; 32],
            version_str: [0; 32],
            target_str: [0; 64],
            protocol_str: [0; 32],
        };
        let status = unsafe { sys::sf_get_build_info(raw, &mut info) };
        Error::from_status(status)?;
        Ok(BuildInfo {
            abi_version: info.abi_version,
            capabilities: Capabilities(info.capabilities),
            build_digest: info.build_digest,
            table_digest: info.table_digest,
            version: c_char_buf_to_string(&info.version_str),
            target: c_char_buf_to_string(&info.target_str),
            protocol: c_char_buf_to_string(&info.protocol_str),
        })
    }

    pub fn sha256(&self, message: &[u8]) -> Result<[u8; 32], Error> {
        let raw = self.inner.ensure_open()?;
        let mut out = [0u8; 32];
        let status = unsafe { sys::sf_sha256(raw, bytes_view(message), &mut out) };
        Error::from_status(status)?;
        Ok(out)
    }

    pub fn ecdsa_verify(
        &self,
        profile: Profile,
        pubkey: &[u8],
        input: &[u8],
        signature: &[u8],
    ) -> Result<VerifyOutcome, Error> {
        let raw = self.inner.ensure_open()?;
        let mut outcome: sys::sf_verify_outcome_t = sys::SF_VERIFY_MALFORMED_INPUT;
        let status = unsafe {
            sys::sf_ecdsa_verify(
                raw,
                profile as sys::sf_profile_t,
                bytes_view(pubkey),
                bytes_view(input),
                bytes_view(signature),
                &mut outcome,
            )
        };
        Error::from_status(status)?;
        VerifyOutcome::from_raw(outcome)
    }

    pub fn ecdsa_verify_cip49(
        &self,
        key33: &[u8; 33],
        digest32: &[u8; 32],
        sig64: &[u8; 64],
    ) -> Result<VerifyOutcome, Error> {
        let raw = self.inner.ensure_open()?;
        let mut outcome: sys::sf_verify_outcome_t = sys::SF_VERIFY_MALFORMED_INPUT;
        let status =
            unsafe { sys::sf_ecdsa_verify_cip49(raw, key33, digest32, sig64, &mut outcome) };
        Error::from_status(status)?;
        VerifyOutcome::from_raw(outcome)
    }

    pub fn open_mt_pool(&self, limits: MtPoolLimits) -> Result<MtPool, Error> {
        let raw_ctx = self.inner.ensure_open()?;
        let raw_limits = sys::sf_mt_pool_limits_t {
            struct_size: size_of::<sys::sf_mt_pool_limits_t>() as u32,
            abi_version: SF_ABI_VERSION,
            workers: limits.workers,
            chunk_size: limits.chunk_size,
            deadline_ms: limits.deadline_ms,
            flags: limits.flags,
        };
        let mut raw_pool: *mut sys::sf_mt_pool_t = ptr::null_mut();
        let status = unsafe { sys::sf_mt_pool_open(raw_ctx, &raw_limits, &mut raw_pool) };
        Error::from_status(status)?;
        if raw_pool.is_null() {
            return Err(Error::SpawnFailed);
        }
        Ok(MtPool {
            _ctx: Arc::clone(&self.inner),
            raw: raw_pool,
            closed: AtomicBool::new(false),
        })
    }

    /// Explicitly drain and destroy the context under exclusive ownership.
    /// Fails with `Error::BadArg` if any `MtPool` handles referencing this context are still live.
    pub fn close(self) -> Result<(), Error> {
        let inner = Arc::try_unwrap(self.inner).map_err(|_| Error::BadArg)?;
        inner.close_once()
    }
}

/// Safe RAII handle to a persistent W-worker public verification pool (`sf_mt_pool_t`).
/// Retains an `Arc` to its parent `ContextInner` so `sf_mt_pool_close` always completes
/// strictly before `sf_context_close`.
pub struct MtPool {
    _ctx: Arc<ContextInner>,
    raw: *mut sys::sf_mt_pool_t,
    closed: AtomicBool,
}

// SAFETY: `libsilverfire` synchronizes `sf_mt_pool_t` calls internally via C mutexes
// and executes verification strictly in external isolated worker processes.
unsafe impl Send for MtPool {}
unsafe impl Sync for MtPool {}

impl MtPool {
    fn ensure_open(&self) -> Result<*mut sys::sf_mt_pool_t, Error> {
        if self.closed.load(Ordering::Acquire) {
            return Err(Error::Closed);
        }
        Ok(self.raw)
    }

    pub fn verify_batch(
        &self,
        batch_id: u64,
        items: &[MtVerifyItem<'_>],
    ) -> Result<(Vec<VerifyOutcome>, MtBatchReceipt), Error> {
        let raw_pool = self.ensure_open()?;
        if items.len() > SF_MAX_BATCH_ITEMS {
            return Err(Error::BadArg);
        }
        let c_items: Vec<sys::sf_mt_verify_item_t> = items
            .iter()
            .map(|it| sys::sf_mt_verify_item_t {
                profile: it.profile as sys::sf_profile_t,
                reserved0: 0,
                pubkey: bytes_view(it.pubkey),
                input: bytes_view(it.input),
                signature: bytes_view(it.signature),
            })
            .collect();
        let mut raw_outcomes = vec![sys::SF_VERIFY_MALFORMED_INPUT; items.len()];
        let mut raw_receipt = sys::sf_mt_batch_receipt_t {
            struct_size: size_of::<sys::sf_mt_batch_receipt_t>() as u32,
            abi_version: SF_ABI_VERSION,
            batch_id: 0,
            epoch: 0,
            workers_used: 0,
            chunk_size: 0,
            item_count: 0,
            first_error_slot: -1,
            canonical_digest: [0u8; 32],
        };

        let items_ptr = if c_items.is_empty() {
            ptr::null()
        } else {
            c_items.as_ptr()
        };
        let outcomes_ptr = if raw_outcomes.is_empty() {
            ptr::null_mut()
        } else {
            raw_outcomes.as_mut_ptr()
        };

        let status = unsafe {
            sys::sf_mt_verify_batch(
                raw_pool,
                batch_id,
                items_ptr,
                c_items.len(),
                outcomes_ptr,
                raw_outcomes.len(),
                &mut raw_receipt,
            )
        };
        Error::from_status(status)?;

        let mut outcomes = Vec::with_capacity(raw_outcomes.len());
        for raw in raw_outcomes {
            outcomes.push(VerifyOutcome::from_raw(raw)?);
        }
        let first_error_slot = if raw_receipt.first_error_slot < 0 {
            None
        } else {
            Some(raw_receipt.first_error_slot as u32)
        };
        let receipt = MtBatchReceipt {
            batch_id: raw_receipt.batch_id,
            epoch: raw_receipt.epoch,
            workers_used: raw_receipt.workers_used,
            chunk_size: raw_receipt.chunk_size,
            item_count: raw_receipt.item_count,
            first_error_slot,
            canonical_digest: raw_receipt.canonical_digest,
        };
        Ok((outcomes, receipt))
    }

    pub fn cancel(&self, batch_id: u64) -> Result<(), Error> {
        let raw_pool = self.ensure_open()?;
        let status = unsafe { sys::sf_mt_pool_cancel(raw_pool, batch_id) };
        Error::from_status(status)
    }

    fn close_once(&self) -> Result<(), Error> {
        if self.closed.swap(true, Ordering::AcqRel) {
            return Err(Error::Closed);
        }
        let status = unsafe { sys::sf_mt_pool_close(self.raw) };
        Error::from_status(status)
    }

    /// Explicitly wait for worker quiescence and release the pool.
    pub fn close(self) -> Result<(), Error> {
        self.close_once()
    }
}

impl Drop for MtPool {
    fn drop(&mut self) {
        let _ = self.close_once();
    }
}

// Compile-time thread-safety proof (`Send + Sync`) grounded in C client transport isolation.
const _: fn() = || {
    fn assert_send_sync<T: Send + Sync>() {}
    assert_send_sync::<Context>();
    assert_send_sync::<MtPool>();
    assert_send_sync::<VerifyOutcome>();
    assert_send_sync::<Error>();
    assert_send_sync::<MtBatchReceipt>();
};

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn linked_c_client_matches_rust_version_and_layout() {
        assert_eq!(runtime_abi_version(), SF_ABI_VERSION);
        assert_eq!(verify_abi_layout(), Ok(()));
    }

    #[test]
    fn abi_constants_and_outcome_decoding_match_c_header() {
        assert_eq!(SF_ABI_VERSION, 0x0001_0000);
        assert_eq!(SF_MAX_WORKERS, 32);
        assert_eq!(SF_MAX_CHUNK_SIZE, 256);
        assert_eq!(SF_MAX_FRAME_BYTES, 4_194_304);
        assert_eq!(SF_MAX_BATCH_ITEMS, 65_536);

        assert_eq!(Error::from_status(sys::SF_OK), Ok(()));
        assert_eq!(Error::from_status(sys::SF_ERR_BAD_ABI), Err(Error::BadAbi));
        assert_eq!(Error::from_status(sys::SF_ERR_BAD_ARG), Err(Error::BadArg));
        assert_eq!(Error::from_status(sys::SF_ERR_CLOSED), Err(Error::Closed));
        assert_eq!(
            Error::from_status(sys::SF_ERR_CANCELLED),
            Err(Error::Cancelled)
        );
        assert_eq!(Error::from_status(sys::SF_ERR_FORKED), Err(Error::Forked));
        assert_eq!(Error::from_status(-99), Err(Error::UnknownStatus(-99)));

        assert_eq!(
            VerifyOutcome::from_raw(sys::SF_VERIFY_VALID),
            Ok(VerifyOutcome::Valid)
        );
        assert_eq!(
            VerifyOutcome::from_raw(sys::SF_VERIFY_INVALID_SIGNATURE),
            Ok(VerifyOutcome::InvalidSignature)
        );
        assert_eq!(
            VerifyOutcome::from_raw(sys::SF_VERIFY_MALFORMED_INPUT),
            Ok(VerifyOutcome::MalformedInput)
        );
        assert_eq!(
            VerifyOutcome::from_raw(99),
            Err(Error::InvalidOutcomeCode(99))
        );
    }
}
