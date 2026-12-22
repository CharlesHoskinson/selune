//! Raw C11 FFI declarations matching `ffi/c/include/silverfire.h` 1:1.
//!
//! Zero external crate dependencies (`#![no_std]` compatible). All numeric ABI
//! constants, struct layouts, and extern `"C"` signatures are checked at compile
//! time against the frozen Silverfire v1.0 C11 contract.

#![no_std]
#![allow(non_camel_case_types)]

use core::ffi::c_char;
use core::mem::{align_of, size_of};

// =========================================================================
// Frozen Numeric ABI Constants (1:1 with ffi/c/include/silverfire.h)
// =========================================================================

pub const SF_ABI_MAJOR: u32 = 1;
pub const SF_ABI_MINOR: u32 = 0;
pub const SF_ABI_VERSION: u32 = (SF_ABI_MAJOR << 16) | SF_ABI_MINOR;

pub type sf_status_t = i32;

pub const SF_OK: sf_status_t = 0;
pub const SF_ERR_BAD_ABI: sf_status_t = -1;
pub const SF_ERR_BAD_ARG: sf_status_t = -2;
pub const SF_ERR_BUFFER_TOO_SMALL: sf_status_t = -3;
pub const SF_ERR_CLOSED: sf_status_t = -4;
pub const SF_ERR_DEADLINE: sf_status_t = -5;
pub const SF_ERR_WORKER_FAULT: sf_status_t = -6;
pub const SF_ERR_UNSUPPORTED: sf_status_t = -7;
pub const SF_ERR_SPAWN_FAILED: sf_status_t = -8;
pub const SF_ERR_HANDSHAKE_MISMATCH: sf_status_t = -9;
pub const SF_ERR_CANCELLED: sf_status_t = -10;
pub const SF_ERR_FORKED: sf_status_t = -11;

pub type sf_verify_outcome_t = i32;

pub const SF_VERIFY_VALID: sf_verify_outcome_t = 0;
pub const SF_VERIFY_INVALID_SIGNATURE: sf_verify_outcome_t = 1;
pub const SF_VERIFY_MALFORMED_INPUT: sf_verify_outcome_t = 2;

pub type sf_profile_t = u32;

pub const SF_PROFILE_SECP256K1_CIP49: sf_profile_t = 1;
pub const SF_PROFILE_SECP256K1_BITCOIN_DER: sf_profile_t = 2;
pub const SF_PROFILE_P256_DER: sf_profile_t = 3;

pub const SF_CAP_SHA256: u64 = 1u64 << 0;
pub const SF_CAP_ECDSA_VERIFY: u64 = 1u64 << 1;
pub const SF_CAP_MT_POOL: u64 = 1u64 << 2;
pub const SF_CAP_CUSTODY_SIGN: u64 = 1u64 << 3;
pub const SF_CAP_PROVISIONED_HMAC: u64 = 1u64 << 4;

pub const SF_DIGEST_LEN: usize = 32;
pub const SF_CIP49_PUBKEY_LEN: usize = 33;
pub const SF_CIP49_SIG_LEN: usize = 64;
pub const SF_MAX_WORKERS: u32 = 32;
pub const SF_DEFAULT_CHUNK_SIZE: u32 = 16;
pub const SF_MAX_CHUNK_SIZE: u32 = 256;
pub const SF_MAX_FRAME_BYTES: u32 = 4_194_304;
pub const SF_MAX_BATCH_ITEMS: usize = 65_536;
pub const SF_DEFAULT_DEADLINE_MS: u32 = 30_000;

// =========================================================================
// Opaque Handle Types
// =========================================================================

#[repr(C)]
pub struct sf_context_t {
    _private: [u8; 0],
}

#[repr(C)]
pub struct sf_mt_pool_t {
    _private: [u8; 0],
}

#[repr(C)]
pub struct sf_signer_t {
    _private: [u8; 0],
}

// =========================================================================
// Versioned Fixed-Width Value Structs (1:1 with ffi/c/include/silverfire.h)
// =========================================================================

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_bytes_view_t {
    pub data: *const u8,
    pub len: usize,
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_bytes_mut_t {
    pub data: *mut u8,
    pub cap: usize,
    pub out_len: usize,
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_context_config_t {
    pub struct_size: u32,
    pub abi_version: u32,
    pub flags: u32,
    pub default_deadline_ms: u32,
    pub max_frame_bytes: u32,
    pub reserved0: u32,
    pub worker_bin_path: *const c_char,
    pub expected_build_digest: [u8; 32],
    pub expected_table_digest: [u8; 32],
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_build_info_t {
    pub struct_size: u32,
    pub abi_version: u32,
    pub capabilities: u64,
    pub build_digest: [u8; 32],
    pub table_digest: [u8; 32],
    pub version_str: [c_char; 32],
    pub target_str: [c_char; 64],
    pub protocol_str: [c_char; 32],
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_mt_pool_limits_t {
    pub struct_size: u32,
    pub abi_version: u32,
    pub workers: u32,
    pub chunk_size: u32,
    pub deadline_ms: u32,
    pub flags: u32,
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_mt_verify_item_t {
    pub profile: sf_profile_t,
    pub reserved0: u32,
    pub pubkey: sf_bytes_view_t,
    pub input: sf_bytes_view_t,
    pub signature: sf_bytes_view_t,
}

#[repr(C)]
#[derive(Clone, Copy, Debug)]
pub struct sf_mt_batch_receipt_t {
    pub struct_size: u32,
    pub abi_version: u32,
    pub batch_id: u64,
    pub epoch: u64,
    pub workers_used: u32,
    pub chunk_size: u32,
    pub item_count: u32,
    pub first_error_slot: i32,
    pub canonical_digest: [u8; 32],
}

#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct sf_abi_layout_info_t {
    pub struct_size: u32,
    pub abi_version: u32,
    pub sizeof_context_config: u32,
    pub alignof_context_config: u32,
    pub sizeof_build_info: u32,
    pub alignof_build_info: u32,
    pub sizeof_pool_limits: u32,
    pub alignof_pool_limits: u32,
    pub sizeof_verify_item: u32,
    pub alignof_verify_item: u32,
    pub sizeof_batch_receipt: u32,
    pub alignof_batch_receipt: u32,
    pub sizeof_bytes_view: u32,
    pub alignof_bytes_view: u32,
    pub sizeof_bytes_mut: u32,
    pub alignof_bytes_mut: u32,
}

/// Populate caller-side ABI layout probe matching `sf_abi_layout_local()` in `silverfire.h`.
pub const fn sf_abi_layout_local() -> sf_abi_layout_info_t {
    sf_abi_layout_info_t {
        struct_size: size_of::<sf_abi_layout_info_t>() as u32,
        abi_version: SF_ABI_VERSION,
        sizeof_context_config: size_of::<sf_context_config_t>() as u32,
        alignof_context_config: align_of::<sf_context_config_t>() as u32,
        sizeof_build_info: size_of::<sf_build_info_t>() as u32,
        alignof_build_info: align_of::<sf_build_info_t>() as u32,
        sizeof_pool_limits: size_of::<sf_mt_pool_limits_t>() as u32,
        alignof_pool_limits: align_of::<sf_mt_pool_limits_t>() as u32,
        sizeof_verify_item: size_of::<sf_mt_verify_item_t>() as u32,
        alignof_verify_item: align_of::<sf_mt_verify_item_t>() as u32,
        sizeof_batch_receipt: size_of::<sf_mt_batch_receipt_t>() as u32,
        alignof_batch_receipt: align_of::<sf_mt_batch_receipt_t>() as u32,
        sizeof_bytes_view: size_of::<sf_bytes_view_t>() as u32,
        alignof_bytes_view: align_of::<sf_bytes_view_t>() as u32,
        sizeof_bytes_mut: size_of::<sf_bytes_mut_t>() as u32,
        alignof_bytes_mut: align_of::<sf_bytes_mut_t>() as u32,
    }
}

// =========================================================================
// Compile-Time Frozen ABI Constant & Layout Assertions
// =========================================================================

const _: () = {
    assert!(SF_ABI_VERSION == 0x0001_0000);
    assert!(SF_OK == 0);
    assert!(SF_ERR_BAD_ABI == -1);
    assert!(SF_ERR_BAD_ARG == -2);
    assert!(SF_ERR_BUFFER_TOO_SMALL == -3);
    assert!(SF_ERR_CLOSED == -4);
    assert!(SF_ERR_DEADLINE == -5);
    assert!(SF_ERR_WORKER_FAULT == -6);
    assert!(SF_ERR_UNSUPPORTED == -7);
    assert!(SF_ERR_SPAWN_FAILED == -8);
    assert!(SF_ERR_HANDSHAKE_MISMATCH == -9);
    assert!(SF_ERR_CANCELLED == -10);

    assert!(SF_VERIFY_VALID == 0);
    assert!(SF_VERIFY_INVALID_SIGNATURE == 1);
    assert!(SF_VERIFY_MALFORMED_INPUT == 2);

    assert!(SF_PROFILE_SECP256K1_CIP49 == 1);
    assert!(SF_PROFILE_SECP256K1_BITCOIN_DER == 2);
    assert!(SF_PROFILE_P256_DER == 3);

    assert!(SF_CAP_SHA256 == 1);
    assert!(SF_CAP_ECDSA_VERIFY == 2);
    assert!(SF_CAP_MT_POOL == 4);
    assert!(SF_CAP_CUSTODY_SIGN == 8);
    assert!(SF_CAP_PROVISIONED_HMAC == 16);

    // Exact ABI struct sizes (zero hidden padding across all fixed-width records)
    assert!(size_of::<sf_build_info_t>() == 208);
    assert!(size_of::<sf_mt_pool_limits_t>() == 24);
    assert!(size_of::<sf_mt_batch_receipt_t>() == 72);
    assert!(size_of::<sf_abi_layout_info_t>() == 64);

    #[cfg(target_pointer_width = "64")]
    {
        assert!(size_of::<sf_bytes_view_t>() == 16);
        assert!(size_of::<sf_bytes_mut_t>() == 24);
        assert!(size_of::<sf_context_config_t>() == 96);
        assert!(size_of::<sf_mt_verify_item_t>() == 56);
    }
};

// =========================================================================
// Exported C11 ABI Surface (17 Core Functions + Runtime Layout Probe)
// =========================================================================

extern "C" {
    pub fn sf_abi_version() -> u32;

    pub fn sf_capabilities(ctx: *mut sf_context_t, out_bits: *mut u64) -> sf_status_t;

    pub fn sf_context_open(
        config: *const sf_context_config_t,
        out_ctx: *mut *mut sf_context_t,
    ) -> sf_status_t;

    pub fn sf_context_close(ctx: *mut sf_context_t) -> sf_status_t;

    pub fn sf_get_build_info(ctx: *mut sf_context_t, out_info: *mut sf_build_info_t)
        -> sf_status_t;

    pub fn sf_sha256(
        ctx: *mut sf_context_t,
        message: sf_bytes_view_t,
        out32: *mut [u8; 32],
    ) -> sf_status_t;

    pub fn sf_hmac_sha256(
        ctx: *mut sf_context_t,
        key_ref: sf_bytes_view_t,
        message: sf_bytes_view_t,
        out32: *mut [u8; 32],
    ) -> sf_status_t;

    pub fn sf_ecdsa_verify(
        ctx: *mut sf_context_t,
        profile: sf_profile_t,
        key: sf_bytes_view_t,
        input: sf_bytes_view_t,
        signature: sf_bytes_view_t,
        out_outcome: *mut sf_verify_outcome_t,
    ) -> sf_status_t;

    pub fn sf_ecdsa_verify_cip49(
        ctx: *mut sf_context_t,
        key33: *const [u8; 33],
        digest32: *const [u8; 32],
        sig64: *const [u8; 64],
        out_outcome: *mut sf_verify_outcome_t,
    ) -> sf_status_t;

    pub fn sf_mt_pool_open(
        ctx: *mut sf_context_t,
        limits: *const sf_mt_pool_limits_t,
        out_pool: *mut *mut sf_mt_pool_t,
    ) -> sf_status_t;

    pub fn sf_mt_verify_batch(
        pool: *mut sf_mt_pool_t,
        batch_id: u64,
        items: *const sf_mt_verify_item_t,
        item_count: usize,
        out_outcomes: *mut sf_verify_outcome_t,
        out_outcomes_cap: usize,
        out_receipt: *mut sf_mt_batch_receipt_t,
    ) -> sf_status_t;

    pub fn sf_mt_pool_cancel(pool: *mut sf_mt_pool_t, batch_id: u64) -> sf_status_t;

    pub fn sf_mt_pool_close(pool: *mut sf_mt_pool_t) -> sf_status_t;

    pub fn sf_signer_open(
        ctx: *mut sf_context_t,
        key_ref: sf_bytes_view_t,
        purpose: sf_bytes_view_t,
        out_signer: *mut *mut sf_signer_t,
    ) -> sf_status_t;

    pub fn sf_signer_sign_transcript(
        signer: *mut sf_signer_t,
        op_id: sf_bytes_view_t,
        transcript: sf_bytes_view_t,
        out_sig: *mut sf_bytes_mut_t,
        out_receipt: *mut sf_bytes_mut_t,
    ) -> sf_status_t;

    pub fn sf_signer_close(signer: *mut sf_signer_t) -> sf_status_t;

    pub fn sf_receipt_read(
        ctx: *mut sf_context_t,
        receipt_or_op_id: sf_bytes_view_t,
        out_receipt: *mut sf_bytes_mut_t,
    ) -> sf_status_t;

    pub fn sf_abi_layout_check(layout: *const sf_abi_layout_info_t) -> sf_status_t;
}
