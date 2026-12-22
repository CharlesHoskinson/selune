//! Application adapter: hashing and signature verification behind one handle.
//!
//! [`Silverfire`] wraps a [`Context`] and fixes the digest length at compile time.
//! It adds no global state and no retries, and it starts a worker pool only when
//! the caller asks for one.
//!
//! Two kinds of result stay separate:
//! - `Ok(VerifyOutcome)` is an answer about the signature: valid, invalid or malformed.
//! - `Err(Error)` means there is no answer, for example because the worker failed.
//!   Never read an error as "invalid signature".

use std::path::Path;

use crate::{
    BuildInfo, Capabilities, Context, ContextConfig, Error, MtPool, MtPoolLimits, MtVerifyItem,
    Profile, VerifyOutcome,
};

/// Handle for hashing and ECDSA verification through one pinned native worker.
///
/// The handle can be shared between threads by reference or in an `Arc`.
/// Dropping it closes the context, once every pool opened from it is gone.
///
/// ```no_run
/// use silverfire::{Error, Profile, Silverfire, VerifyOutcome};
///
/// fn check(pubkey: &[u8], message: &[u8], signature: &[u8]) -> Result<bool, Error> {
///     let sf = Silverfire::open("/opt/silverfire/selune-mcw")?;
///     let digest = sf.sha256(message)?;
///     match sf.verify(Profile::P256Der, pubkey, &digest, signature)? {
///         VerifyOutcome::Valid => Ok(true),
///         VerifyOutcome::InvalidSignature | VerifyOutcome::MalformedInput => Ok(false),
///     }
/// }
/// ```
pub struct Silverfire {
    context: Context,
}

impl Silverfire {
    /// Open a handle on the worker binary at `path`, with default limits.
    ///
    /// The path must be absolute. It is the trust anchor, so it must name a file
    /// that you control. Use [`Silverfire::from_config`] to pin the expected
    /// digests as well.
    ///
    /// # Errors
    ///
    /// [`Error::BadArg`] if the path is relative, is not UTF-8 or contains a NUL byte.
    /// Other errors come from the ABI check, the worker start or its handshake.
    pub fn open(path: impl AsRef<Path>) -> Result<Self, Error> {
        Self::from_config(&ContextConfig::new(path)?)
    }

    /// Open a handle with an explicit configuration.
    ///
    /// # Errors
    ///
    /// As for [`Silverfire::open`], and an error if a setting is out of range or
    /// an expected digest does not match.
    pub fn from_config(config: &ContextConfig) -> Result<Self, Error> {
        Ok(Self {
            context: Context::open(config)?,
        })
    }

    /// Hash `message` with SHA-256.
    ///
    /// # Errors
    ///
    /// [`Error::BadArg`] if the message does not fit in one frame
    /// (`ContextConfig::max_frame_bytes` less 4 bytes), otherwise a worker error.
    pub fn sha256(&self, message: &[u8]) -> Result<[u8; 32], Error> {
        self.context.sha256(message)
    }

    /// Verify an ECDSA `signature` over a 32-byte `digest`.
    ///
    /// This method does not hash. Pass the digest of the message, for example from
    /// [`Silverfire::sha256`]. The profile sets the key and signature encoding.
    ///
    /// # Errors
    ///
    /// An error means that no verdict exists. A bad key or signature encoding is
    /// not an error: it gives `Ok(VerifyOutcome::MalformedInput)`. Input too large
    /// for one frame is [`Error::BadArg`].
    pub fn verify(
        &self,
        profile: Profile,
        pubkey: &[u8],
        digest: &[u8; 32],
        signature: &[u8],
    ) -> Result<VerifyOutcome, Error> {
        self.context
            .ecdsa_verify(profile, pubkey, digest, signature)
    }

    /// Return the version, target and digests that the worker reported.
    ///
    /// # Errors
    ///
    /// Any error from the native client.
    pub fn build_info(&self) -> Result<BuildInfo, Error> {
        self.context.build_info()
    }

    /// Return the features that this worker supports.
    ///
    /// # Errors
    ///
    /// Any error from the native client.
    pub fn capabilities(&self) -> Result<Capabilities, Error> {
        self.context.capabilities()
    }

    /// Start a pool of worker processes for batch verification.
    ///
    /// Nothing else in this type starts a pool. Build the items with
    /// [`Silverfire::batch_item`] and pass them to [`MtPool::verify_batch`], which
    /// returns one outcome per item, in order. The pool keeps the context alive.
    ///
    /// ```no_run
    /// use silverfire::{Error, MtPoolLimits, Profile, Silverfire, VerifyOutcome};
    ///
    /// fn check_all(
    ///     sf: &Silverfire,
    ///     pubkey: &[u8],
    ///     signed: &[([u8; 32], Vec<u8>)],
    /// ) -> Result<Vec<VerifyOutcome>, Error> {
    ///     let pool = sf.open_pool(MtPoolLimits::new(4))?;
    ///     let items: Vec<_> = signed
    ///         .iter()
    ///         .map(|(digest, sig)| Silverfire::batch_item(Profile::P256Der, pubkey, digest, sig))
    ///         .collect();
    ///     let (outcomes, _receipt) = pool.verify_batch(1, &items)?;
    ///     pool.close()?;
    ///     Ok(outcomes)
    /// }
    /// ```
    ///
    /// # Errors
    ///
    /// [`Error::BadArg`] if a limit is out of range, for example 0 workers or more
    /// than [`SF_MAX_WORKERS`](crate::SF_MAX_WORKERS), otherwise an error from
    /// starting the workers.
    pub fn open_pool(&self, limits: MtPoolLimits) -> Result<MtPool, Error> {
        self.context.open_mt_pool(limits)
    }

    /// Build one borrowed batch item, with the digest length checked by the compiler.
    pub fn batch_item<'a>(
        profile: Profile,
        pubkey: &'a [u8],
        digest: &'a [u8; 32],
        signature: &'a [u8],
    ) -> MtVerifyItem<'a> {
        MtVerifyItem {
            profile,
            pubkey,
            input: digest,
            signature,
        }
    }

    /// Borrow the underlying context for calls that this adapter does not cover.
    pub fn context(&self) -> &Context {
        &self.context
    }

    /// Close the handle and report any error, which a plain drop would discard.
    ///
    /// # Errors
    ///
    /// [`Error::BadArg`] if a pool from this handle is still open. The handle is
    /// consumed in that case too, and the context closes with the last pool.
    pub fn close(self) -> Result<(), Error> {
        self.context.close()
    }
}

// The adapter must stay usable from several threads at once.
const _: fn() = || {
    fn assert_send_sync<T: Send + Sync>() {}
    assert_send_sync::<Silverfire>();
};

#[cfg(test)]
mod tests {
    use super::*;

    // These tests start no worker. Live verdicts are covered by the corpus checks.

    #[test]
    fn open_rejects_unusable_paths() {
        assert_eq!(Silverfire::open("").err(), Some(Error::BadArg));
        assert_eq!(
            Silverfire::open("relative/selune-mcw").err(),
            Some(Error::BadArg)
        );
        assert_eq!(
            Silverfire::open("worker\0suffix").err(),
            Some(Error::BadArg)
        );
    }

    #[cfg(unix)]
    #[test]
    fn open_rejects_non_utf8_path() {
        use std::ffi::OsStr;
        use std::os::unix::ffi::OsStrExt;

        let path = Path::new(OsStr::from_bytes(b"/tmp/\xff"));
        assert_eq!(Silverfire::open(path).err(), Some(Error::BadArg));
    }

    #[test]
    fn missing_worker_is_an_error() {
        let path = "/nonexistent/silverfire-adapter-test/selune-mcw";
        assert!(Silverfire::open(path).is_err());
    }

    #[test]
    fn from_config_rejects_unsupported_flags() {
        let mut config = ContextConfig::new("/nonexistent/selune-mcw").unwrap();
        config.flags = 1;
        assert_eq!(Silverfire::from_config(&config).err(), Some(Error::BadArg));
    }

    #[test]
    fn batch_item_keeps_each_field_in_place() {
        let (pubkey, digest, signature) = ([2u8; 33], [7u8; 32], [9u8; 64]);
        for profile in [
            Profile::Secp256k1Cip49,
            Profile::Secp256k1BitcoinDer,
            Profile::P256Der,
        ] {
            let item = Silverfire::batch_item(profile, &pubkey, &digest, &signature);
            assert_eq!(item.profile, profile);
            assert_eq!(item.pubkey, pubkey);
            assert_eq!(item.input, digest);
            assert_eq!(item.signature, signature);
        }
    }
}
