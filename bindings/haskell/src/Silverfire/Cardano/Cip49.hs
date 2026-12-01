{-# LANGUAGE ForeignFunctionInterface #-}

-- | Cardano Plutus V3 CIP-49 safe FFI bindings for Silverfire v1.0 (@libsilverfire@).
--
-- Matches @ffi/c/include/silverfire.h@ 1:1 on all numeric ABI constants, struct
-- layouts, and @ccall safe@ C entrypoints:
--
-- * Uses @ccall safe@ so GHC's multi-threaded RTS (@+RTS -N@) releases the
--   calling Capability while @libsilverfire@ communicates with isolated
--   @selune-mcw@ worker processes.
-- * Pins every input 'ByteString' via 'BS.useAsCStringLen' across the entire
--   FFI call so buffers stay live and non-moving.
-- * Separates transport/lifecycle failures ('SfError') from the 3-way Plutus V3
--   CIP-49 verification ADT ('Cip49Valid' | 'Cip49InvalidSignature' |
--   'Cip49MalformedInput').
-- * Enforces deterministic resource teardown via 'bracket' ('withContext',
--   'withMtPool').
module Silverfire.Cardano.Cip49
  ( -- * Frozen ABI constants (1:1 with silverfire.h)
    sfAbiMajor
  , sfAbiMinor
  , sfAbiVersion
  , sfOk
  , sfErrBadAbi
  , sfErrBadArg
  , sfErrBufferTooSmall
  , sfErrClosed
  , sfErrDeadline
  , sfErrWorkerFault
  , sfErrUnsupported
  , sfErrSpawnFailed
  , sfErrHandshakeMismatch
  , sfErrCancelled
  , sfVerifyValid
  , sfVerifyInvalidSignature
  , sfVerifyMalformedInput
  , sfProfileSecp256k1Cip49
  , sfProfileSecp256k1BitcoinDer
  , sfProfileP256Der
  , sfCapSha256
  , sfCapEcdsaVerify
  , sfCapMtPool
  , sfCapCustodySign
  , sfCapProvisionedHmac
  , sfDigestLen
  , sfCip49PubkeyLen
  , sfCip49SigLen
  , sfMaxWorkers
  , sfDefaultChunkSize
  , sfMaxChunkSize
  , sfDefaultDeadlineMs
  , sfMaxFrameBytes
  , sfMaxBatchItems
    -- * Typed Cardano & Transport ADTs
  , SfError (..)
  , Cip49Outcome (..)
  , SfProfile (..)
  , Context
  , ContextConfig (..)
  , defaultContextConfig
  , MtPool
  , MtPoolLimits (..)
  , defaultMtPoolLimits
  , MtVerifyItem (..)
  , MtBatchReceipt (..)
    -- * Bracketed Lifecycle & Verification API
  , runtimeAbiVersion
  , verifyAbiLayout
  , withContext
  , openContext
  , closeContext
  , queryCapabilities
  , verifyEcdsaCip49
  , withMtPool
  , openMtPool
  , closeMtPool
  , verifyBatch
  , cancelBatch
    -- * Raw C11 FFI imports (1:1 with silverfire.h)
  , SfContext
  , SfMtPool
  , SfContextConfigRaw (..)
  , SfMtPoolLimitsRaw (..)
  , SfBytesViewRaw (..)
  , SfMtVerifyItemRaw (..)
  , SfMtBatchReceiptRaw (..)
  , SfAbiLayoutInfoRaw (..)
  , c_sf_abi_version
  , c_sf_abi_layout_check
  , c_sf_capabilities
  , c_sf_context_open
  , c_sf_context_close
  , c_sf_ecdsa_verify_cip49
  , c_sf_mt_pool_open
  , c_sf_mt_verify_batch
  , c_sf_mt_pool_cancel
  , c_sf_mt_pool_close
  ) where

import Control.Exception (bracket, mask_)
import Control.Monad (void)
import Data.Bits (shiftL)
import Data.ByteString (ByteString)
import qualified Data.ByteString as BS
import Data.Int (Int32)
import Data.Word (Word32, Word64, Word8)
import Foreign.C.String (CString, withCString)
import Foreign.C.Types (CSize)
import Foreign.Marshal.Alloc (alloca)
import Foreign.Marshal.Array (allocaArray, peekArray, pokeArray)
import Foreign.Marshal.Utils (copyBytes, fillBytes)
import Foreign.Ptr (Ptr, castPtr, nullPtr, plusPtr)
import Foreign.Storable (Storable (..))

-- =========================================================================
-- Frozen Numeric ABI Constants (1:1 with ffi/c/include/silverfire.h)
-- =========================================================================

sfAbiMajor :: Word32
sfAbiMajor = 1

sfAbiMinor :: Word32
sfAbiMinor = 0

sfAbiVersion :: Word32
sfAbiVersion = (sfAbiMajor `shiftL` 16) + sfAbiMinor

sfOk, sfErrBadAbi, sfErrBadArg, sfErrBufferTooSmall, sfErrClosed :: Int32
sfErrDeadline, sfErrWorkerFault, sfErrUnsupported, sfErrSpawnFailed :: Int32
sfErrHandshakeMismatch, sfErrCancelled :: Int32
sfOk                   = 0
sfErrBadAbi            = -1
sfErrBadArg            = -2
sfErrBufferTooSmall    = -3
sfErrClosed            = -4
sfErrDeadline          = -5
sfErrWorkerFault       = -6
sfErrUnsupported       = -7
sfErrSpawnFailed       = -8
sfErrHandshakeMismatch = -9
sfErrCancelled         = -10

sfVerifyValid, sfVerifyInvalidSignature, sfVerifyMalformedInput :: Int32
sfVerifyValid            = 0
sfVerifyInvalidSignature = 1
sfVerifyMalformedInput   = 2

sfProfileSecp256k1Cip49, sfProfileSecp256k1BitcoinDer, sfProfileP256Der :: Word32
sfProfileSecp256k1Cip49       = 1
sfProfileSecp256k1BitcoinDer  = 2
sfProfileP256Der              = 3

sfCapSha256, sfCapEcdsaVerify, sfCapMtPool, sfCapCustodySign, sfCapProvisionedHmac :: Word64
sfCapSha256          = 1 `shiftL` 0
sfCapEcdsaVerify     = 1 `shiftL` 1
sfCapMtPool          = 1 `shiftL` 2
sfCapCustodySign     = 1 `shiftL` 3
sfCapProvisionedHmac = 1 `shiftL` 4

sfDigestLen, sfCip49PubkeyLen, sfCip49SigLen :: Int
sfDigestLen      = 32
sfCip49PubkeyLen = 33
sfCip49SigLen    = 64

sfMaxWorkers, sfDefaultChunkSize, sfMaxChunkSize, sfDefaultDeadlineMs :: Word32
sfMaxFrameBytes, sfMaxBatchItems :: Word32
sfMaxWorkers        = 32
sfDefaultChunkSize  = 16
sfMaxChunkSize      = 256
sfDefaultDeadlineMs = 30000
sfMaxFrameBytes     = 4194304
sfMaxBatchItems     = 65536

-- =========================================================================
-- High-Level Typed ADTs
-- =========================================================================

-- | Transport and lifecycle error codes mapped 1:1 from @sf_status_t@.
data SfError
  = SfBadAbi
  | SfBadArg
  | SfBufferTooSmall
  | SfClosed
  | SfDeadlineExceeded
  | SfWorkerFault
  | SfUnsupported
  | SfSpawnFailed
  | SfHandshakeMismatch
  | SfCancelled
  | SfUnknownStatus !Int32
  | SfInvalidOutcomeCode !Int32
  deriving (Eq, Ord, Show, Read)

statusToEither :: Int32 -> Either SfError ()
statusToEither s
  | s == sfOk                   = Right ()
  | s == sfErrBadAbi            = Left SfBadAbi
  | s == sfErrBadArg            = Left SfBadArg
  | s == sfErrBufferTooSmall    = Left SfBufferTooSmall
  | s == sfErrClosed            = Left SfClosed
  | s == sfErrDeadline          = Left SfDeadlineExceeded
  | s == sfErrWorkerFault       = Left SfWorkerFault
  | s == sfErrUnsupported       = Left SfUnsupported
  | s == sfErrSpawnFailed       = Left SfSpawnFailed
  | s == sfErrHandshakeMismatch = Left SfHandshakeMismatch
  | s == sfErrCancelled         = Left SfCancelled
  | otherwise                   = Left (SfUnknownStatus s)

-- | Cardano Plutus V3 CIP-49 3-way verification outcome (@sf_verify_outcome_t@).
-- Strictly separates Plutus @False@ ('Cip49InvalidSignature', including high-S)
-- from Plutus builtin evaluation error ('Cip49MalformedInput').
data Cip49Outcome
  = Cip49Valid
  | Cip49InvalidSignature
  | Cip49MalformedInput
  deriving (Eq, Ord, Show, Read)

decodeOutcome :: Int32 -> Either SfError Cip49Outcome
decodeOutcome c
  | c == sfVerifyValid            = Right Cip49Valid
  | c == sfVerifyInvalidSignature = Right Cip49InvalidSignature
  | c == sfVerifyMalformedInput   = Right Cip49MalformedInput
  | otherwise                     = Left (SfInvalidOutcomeCode c)

data SfProfile
  = ProfileSecp256k1Cip49
  | ProfileSecp256k1BitcoinDer
  | ProfileP256Der
  deriving (Eq, Ord, Show, Read)

profileToWord32 :: SfProfile -> Word32
profileToWord32 ProfileSecp256k1Cip49      = sfProfileSecp256k1Cip49
profileToWord32 ProfileSecp256k1BitcoinDer = sfProfileSecp256k1BitcoinDer
profileToWord32 ProfileP256Der             = sfProfileP256Der

-- | Opaque C handle phantom types matching @sf_context_t@ and @sf_mt_pool_t@.
data SfContext
data SfMtPool

newtype Context = Context { unContext :: Ptr SfContext }
  deriving (Eq, Show)

newtype MtPool = MtPool { unMtPool :: Ptr SfMtPool }
  deriving (Eq, Show)

data ContextConfig = ContextConfig
  { cfgWorkerBinPath       :: !FilePath
  , cfgFlags               :: !Word32
  , cfgDefaultDeadlineMs   :: !Word32
  , cfgMaxFrameBytes       :: !Word32
  , cfgExpectedBuildDigest :: !ByteString
  , cfgExpectedTableDigest :: !ByteString
  }
  deriving (Eq, Show)

defaultContextConfig :: FilePath -> ContextConfig
defaultContextConfig workerBin =
  ContextConfig
    { cfgWorkerBinPath       = workerBin
    , cfgFlags               = 0
    , cfgDefaultDeadlineMs   = sfDefaultDeadlineMs
    , cfgMaxFrameBytes       = sfMaxFrameBytes
    , cfgExpectedBuildDigest = BS.replicate 32 0
    , cfgExpectedTableDigest = BS.replicate 32 0
    }

data MtPoolLimits = MtPoolLimits
  { limWorkers    :: !Word32
  , limChunkSize  :: !Word32
  , limDeadlineMs :: !Word32
  , limFlags      :: !Word32
  }
  deriving (Eq, Show)

defaultMtPoolLimits :: Word32 -> MtPoolLimits
defaultMtPoolLimits w =
  MtPoolLimits
    { limWorkers    = w
    , limChunkSize  = sfDefaultChunkSize
    , limDeadlineMs = sfDefaultDeadlineMs
    , limFlags      = 0
    }

data MtVerifyItem = MtVerifyItem
  { itemProfile   :: !SfProfile
  , itemPubkey    :: !ByteString
  , itemInput     :: !ByteString
  , itemSignature :: !ByteString
  }
  deriving (Eq, Show)

data MtBatchReceipt = MtBatchReceipt
  { receiptBatchId         :: !Word64
  , receiptEpoch           :: !Word64
  , receiptWorkersUsed     :: !Word32
  , receiptChunkSize       :: !Word32
  , receiptItemCount       :: !Word32
  , receiptFirstErrorSlot  :: !(Maybe Word32)
  , receiptCanonicalDigest :: !ByteString
  }
  deriving (Eq, Show)

-- =========================================================================
-- Raw Storable Structs (Exact 64-bit C11 Layout Matching silverfire.h)
-- =========================================================================

-- | Exact layout of @sf_bytes_view_t@ (16 bytes, align 8).
data SfBytesViewRaw = SfBytesViewRaw
  { bvData :: !(Ptr Word8)
  , bvLen  :: !CSize
  }

instance Storable SfBytesViewRaw where
  sizeOf _    = 16
  alignment _ = 8
  peek p =
    SfBytesViewRaw
      <$> peekByteOff p 0
      <*> peekByteOff p 8
  poke p v = do
    pokeByteOff p 0 (bvData v)
    pokeByteOff p 8 (bvLen v)

-- | Exact layout of @sf_context_config_t@ (96 bytes, align 8).
data SfContextConfigRaw = SfContextConfigRaw
  { rawCfgFlags             :: !Word32
  , rawCfgDefaultDeadlineMs :: !Word32
  , rawCfgMaxFrameBytes     :: !Word32
  , rawCfgWorkerBinPath     :: !CString
  , rawCfgBuildDigest       :: !ByteString
  , rawCfgTableDigest       :: !ByteString
  }

instance Storable SfContextConfigRaw where
  sizeOf _    = 96
  alignment _ = 8
  peek p = do
    fl  <- peekByteOff p 8
    dl  <- peekByteOff p 12
    mf  <- peekByteOff p 16
    wp  <- peekByteOff p 24
    bd  <- BS.packCStringLen (castPtr (p `plusPtr` 32), 32)
    td  <- BS.packCStringLen (castPtr (p `plusPtr` 64), 32)
    pure (SfContextConfigRaw fl dl mf wp bd td)
  poke p v = do
    fillBytes (castPtr p :: Ptr Word8) 0 96
    pokeByteOff p 0 (96 :: Word32)
    pokeByteOff p 4 sfAbiVersion
    pokeByteOff p 8 (rawCfgFlags v)
    pokeByteOff p 12 (rawCfgDefaultDeadlineMs v)
    pokeByteOff p 16 (rawCfgMaxFrameBytes v)
    pokeByteOff p 20 (0 :: Word32)
    pokeByteOff p 24 (rawCfgWorkerBinPath v)
    pokeDigest32 (p `plusPtr` 32) (rawCfgBuildDigest v)
    pokeDigest32 (p `plusPtr` 64) (rawCfgTableDigest v)

-- | Exact layout of @sf_mt_pool_limits_t@ (24 bytes, align 4).
data SfMtPoolLimitsRaw = SfMtPoolLimitsRaw
  { rawLimWorkers    :: !Word32
  , rawLimChunkSize  :: !Word32
  , rawLimDeadlineMs :: !Word32
  , rawLimFlags      :: !Word32
  }

instance Storable SfMtPoolLimitsRaw where
  sizeOf _    = 24
  alignment _ = 4
  peek p =
    SfMtPoolLimitsRaw
      <$> peekByteOff p 8
      <*> peekByteOff p 12
      <*> peekByteOff p 16
      <*> peekByteOff p 20
  poke p v = do
    pokeByteOff p 0 (24 :: Word32)
    pokeByteOff p 4 sfAbiVersion
    pokeByteOff p 8 (rawLimWorkers v)
    pokeByteOff p 12 (rawLimChunkSize v)
    pokeByteOff p 16 (rawLimDeadlineMs v)
    pokeByteOff p 20 (rawLimFlags v)

-- | Exact layout of @sf_mt_verify_item_t@ (56 bytes, align 8).
data SfMtVerifyItemRaw = SfMtVerifyItemRaw
  { rawItemProfile :: !Word32
  , rawItemPubkey  :: !SfBytesViewRaw
  , rawItemInput   :: !SfBytesViewRaw
  , rawItemSig     :: !SfBytesViewRaw
  }

instance Storable SfMtVerifyItemRaw where
  sizeOf _    = 56
  alignment _ = 8
  peek p =
    SfMtVerifyItemRaw
      <$> peekByteOff p 0
      <*> peekByteOff p 8
      <*> peekByteOff p 24
      <*> peekByteOff p 40
  poke p v = do
    pokeByteOff p 0 (rawItemProfile v)
    pokeByteOff p 4 (0 :: Word32)
    pokeByteOff p 8 (rawItemPubkey v)
    pokeByteOff p 24 (rawItemInput v)
    pokeByteOff p 40 (rawItemSig v)

-- | Exact layout of @sf_mt_batch_receipt_t@ (72 bytes, align 8).
data SfMtBatchReceiptRaw = SfMtBatchReceiptRaw
  { rawRecBatchId         :: !Word64
  , rawRecEpoch           :: !Word64
  , rawRecWorkersUsed     :: !Word32
  , rawRecChunkSize       :: !Word32
  , rawRecItemCount       :: !Word32
  , rawRecFirstErrorSlot  :: !Int32
  , rawRecCanonicalDigest :: !ByteString
  }

instance Storable SfMtBatchReceiptRaw where
  sizeOf _    = 72
  alignment _ = 8
  peek p = do
    bid <- peekByteOff p 8
    ep  <- peekByteOff p 16
    wu  <- peekByteOff p 24
    cs  <- peekByteOff p 28
    ic  <- peekByteOff p 32
    fe  <- peekByteOff p 36
    cd  <- BS.packCStringLen (castPtr (p `plusPtr` 40), 32)
    pure (SfMtBatchReceiptRaw bid ep wu cs ic fe cd)
  poke p v = do
    fillBytes (castPtr p :: Ptr Word8) 0 72
    pokeByteOff p 0 (72 :: Word32)
    pokeByteOff p 4 sfAbiVersion
    pokeByteOff p 8 (rawRecBatchId v)
    pokeByteOff p 16 (rawRecEpoch v)
    pokeByteOff p 24 (rawRecWorkersUsed v)
    pokeByteOff p 28 (rawRecChunkSize v)
    pokeByteOff p 32 (rawRecItemCount v)
    pokeByteOff p 36 (rawRecFirstErrorSlot v)
    pokeDigest32 (p `plusPtr` 40) (rawRecCanonicalDigest v)

-- | Exact layout of @sf_abi_layout_info_t@ (64 bytes, align 4).
data SfAbiLayoutInfoRaw = SfAbiLayoutInfoRaw

instance Storable SfAbiLayoutInfoRaw where
  sizeOf _    = 64
  alignment _ = 4
  peek _ = pure SfAbiLayoutInfoRaw
  poke p _ = do
    pokeByteOff p 0  (64  :: Word32) -- struct_size
    pokeByteOff p 4  sfAbiVersion    -- abi_version
    pokeByteOff p 8  (96  :: Word32) -- sizeof_context_config
    pokeByteOff p 12 (8   :: Word32) -- alignof_context_config
    pokeByteOff p 16 (208 :: Word32) -- sizeof_build_info
    pokeByteOff p 20 (8   :: Word32) -- alignof_build_info
    pokeByteOff p 24 (24  :: Word32) -- sizeof_pool_limits
    pokeByteOff p 28 (4   :: Word32) -- alignof_pool_limits
    pokeByteOff p 32 (56  :: Word32) -- sizeof_verify_item
    pokeByteOff p 36 (8   :: Word32) -- alignof_verify_item
    pokeByteOff p 40 (72  :: Word32) -- sizeof_batch_receipt
    pokeByteOff p 44 (8   :: Word32) -- alignof_batch_receipt
    pokeByteOff p 48 (16  :: Word32) -- sizeof_bytes_view
    pokeByteOff p 52 (8   :: Word32) -- alignof_bytes_view
    pokeByteOff p 56 (24  :: Word32) -- sizeof_bytes_mut
    pokeByteOff p 60 (8   :: Word32) -- alignof_bytes_mut

pokeDigest32 :: Ptr Word8 -> ByteString -> IO ()
pokeDigest32 dst bs =
  if BS.length bs == 32
    then BS.useAsCStringLen bs $ \(src, _) -> copyBytes dst (castPtr src) 32
    else fillBytes dst 0 32

-- =========================================================================
-- Foreign C11 Imports (`ccall safe` for GHC +RTS -N Compatibility)
-- =========================================================================

foreign import ccall safe "sf_abi_version"
  c_sf_abi_version :: IO Word32

foreign import ccall safe "sf_abi_layout_check"
  c_sf_abi_layout_check :: Ptr SfAbiLayoutInfoRaw -> IO Int32

foreign import ccall safe "sf_capabilities"
  c_sf_capabilities :: Ptr SfContext -> Ptr Word64 -> IO Int32

foreign import ccall safe "sf_context_open"
  c_sf_context_open :: Ptr SfContextConfigRaw -> Ptr (Ptr SfContext) -> IO Int32

foreign import ccall safe "sf_context_close"
  c_sf_context_close :: Ptr SfContext -> IO Int32

foreign import ccall safe "sf_ecdsa_verify_cip49"
  c_sf_ecdsa_verify_cip49
    :: Ptr SfContext
    -> Ptr Word8 -- ^ key33 (33 bytes)
    -> Ptr Word8 -- ^ digest32 (32 bytes)
    -> Ptr Word8 -- ^ sig64 (64 bytes)
    -> Ptr Int32 -- ^ out_outcome (sf_verify_outcome_t*)
    -> IO Int32

foreign import ccall safe "sf_mt_pool_open"
  c_sf_mt_pool_open
    :: Ptr SfContext
    -> Ptr SfMtPoolLimitsRaw
    -> Ptr (Ptr SfMtPool)
    -> IO Int32

foreign import ccall safe "sf_mt_verify_batch"
  c_sf_mt_verify_batch
    :: Ptr SfMtPool
    -> Word64                -- ^ batch_id
    -> Ptr SfMtVerifyItemRaw -- ^ items
    -> CSize                 -- ^ item_count
    -> Ptr Int32             -- ^ out_outcomes
    -> CSize                 -- ^ out_outcomes_cap
    -> Ptr SfMtBatchReceiptRaw
    -> IO Int32

foreign import ccall safe "sf_mt_pool_cancel"
  c_sf_mt_pool_cancel :: Ptr SfMtPool -> Word64 -> IO Int32

foreign import ccall safe "sf_mt_pool_close"
  c_sf_mt_pool_close :: Ptr SfMtPool -> IO Int32

-- =========================================================================
-- Safe Resource-Bracketed Haskell API
-- =========================================================================

runtimeAbiVersion :: IO Word32
runtimeAbiVersion = c_sf_abi_version

verifyAbiLayout :: IO (Either SfError ())
verifyAbiLayout
  | sizeOf (nullPtr :: Ptr Word8) /= 8 || sizeOf (0 :: CSize) /= 8 =
      pure (Left SfBadAbi)
  | otherwise =
      alloca $ \pLayout -> do
        poke pLayout SfAbiLayoutInfoRaw
        statusToEither <$> c_sf_abi_layout_check pLayout

-- | Open a Silverfire verification context after validating ABI version and struct layout.
openContext :: ContextConfig -> IO (Either SfError Context)
openContext cfg
  | null (cfgWorkerBinPath cfg) = pure (Left SfBadArg)
  | BS.length (cfgExpectedBuildDigest cfg) /= 32 = pure (Left SfBadArg)
  | BS.length (cfgExpectedTableDigest cfg) /= 32 = pure (Left SfBadArg)
  | otherwise = do
      abi <- runtimeAbiVersion
      if abi /= sfAbiVersion
        then pure (Left SfBadAbi)
        else do
          layoutRes <- verifyAbiLayout
          case layoutRes of
            Left err -> pure (Left err)
            Right () ->
              withCString (cfgWorkerBinPath cfg) $ \cPath ->
                alloca $ \pCfg ->
                  alloca $ \ppCtx -> do
                    poke pCfg SfContextConfigRaw
                      { rawCfgFlags             = cfgFlags cfg
                      , rawCfgDefaultDeadlineMs = cfgDefaultDeadlineMs cfg
                      , rawCfgMaxFrameBytes     = cfgMaxFrameBytes cfg
                      , rawCfgWorkerBinPath     = cPath
                      , rawCfgBuildDigest       = cfgExpectedBuildDigest cfg
                      , rawCfgTableDigest       = cfgExpectedTableDigest cfg
                      }
                    poke ppCtx nullPtr
                    st <- c_sf_context_open pCfg ppCtx
                    case statusToEither st of
                      Left err -> pure (Left err)
                      Right () -> do
                        pCtx <- peek ppCtx
                        if pCtx == nullPtr
                          then pure (Left SfSpawnFailed)
                          else pure (Right (Context pCtx))

closeContext :: Context -> IO (Either SfError ())
closeContext (Context pCtx) = statusToEither <$> c_sf_context_close pCtx

-- | Exception-safe bracketed lifecycle for a Silverfire 'Context'.
--
-- Callers MUST NOT allow the 'Context' handle to escape the bracket scope.
-- As defense-in-depth, @libsilverfire@ encodes handles as generation-tagged
-- opaque tokens so any stale handle used after 'withContext' unwinds (even
-- across >64 handle-table slot reuse cycles) fails closed with @Left SfClosed@
-- and never aliases a newly opened context.
withContext
  :: ContextConfig
  -> (Context -> IO a)
  -> IO (Either SfError a)
withContext cfg action =
  bracket
    (openContext cfg)
    (\res -> case res of
      Left _    -> pure ()
      Right ctx -> mask_ (void (closeContext ctx)))
    (\res -> case res of
      Left err  -> pure (Left err)
      Right ctx -> Right <$> action ctx)

queryCapabilities :: Context -> IO (Either SfError Word64)
queryCapabilities (Context pCtx) =
  alloca $ \pBits -> do
    poke pBits 0
    st <- c_sf_capabilities pCtx pBits
    case statusToEither st of
      Left err -> pure (Left err)
      Right () -> Right <$> peek pBits

-- | Cardano Plutus V3 CIP-49 @verifyEcdsaSecp256k1Signature@ verification.
--
-- Exact length checks (33-byte compressed pubkey, 32-byte digest, 64-byte raw
-- @r || s@ signature) return @Right Cip49MalformedInput@ directly, matching
-- Plutus V3 builtin evaluation-error semantics. Well-formed inputs pin caller
-- 'ByteString' buffers via 'BS.useAsCStringLen' across @ccall safe@
-- @sf_ecdsa_verify_cip49@ and distinguish 'Cip49Valid', 'Cip49InvalidSignature'
-- (including high-S), and 'Cip49MalformedInput' (e.g. off-curve key).
verifyEcdsaCip49
  :: Context
  -> ByteString -- ^ 33-byte SEC1 compressed secp256k1 public key
  -> ByteString -- ^ 32-byte message hash digest
  -> ByteString -- ^ 64-byte raw (r || s) signature
  -> IO (Either SfError Cip49Outcome)
verifyEcdsaCip49 (Context pCtx) key33 digest32 sig64
  | BS.length key33 /= sfCip49PubkeyLen = pure (Right Cip49MalformedInput)
  | BS.length digest32 /= sfDigestLen   = pure (Right Cip49MalformedInput)
  | BS.length sig64 /= sfCip49SigLen    = pure (Right Cip49MalformedInput)
  | otherwise =
      BS.useAsCStringLen key33 $ \(pKey, _) ->
        BS.useAsCStringLen digest32 $ \(pDig, _) ->
          BS.useAsCStringLen sig64 $ \(pSig, _) ->
            alloca $ \pOut -> do
              poke pOut sfVerifyMalformedInput
              st <- c_sf_ecdsa_verify_cip49
                pCtx
                (castPtr pKey)
                (castPtr pDig)
                (castPtr pSig)
                pOut
              case statusToEither st of
                Left err -> pure (Left err)
                Right () -> decodeOutcome <$> peek pOut

openMtPool :: Context -> MtPoolLimits -> IO (Either SfError MtPool)
openMtPool (Context pCtx) lim =
  alloca $ \pLim ->
    alloca $ \ppPool -> do
      poke pLim SfMtPoolLimitsRaw
        { rawLimWorkers    = limWorkers lim
        , rawLimChunkSize  = limChunkSize lim
        , rawLimDeadlineMs = limDeadlineMs lim
        , rawLimFlags      = limFlags lim
        }
      poke ppPool nullPtr
      st <- c_sf_mt_pool_open pCtx pLim ppPool
      case statusToEither st of
        Left err -> pure (Left err)
        Right () -> do
          pPool <- peek ppPool
          if pPool == nullPtr
            then pure (Left SfSpawnFailed)
            else pure (Right (MtPool pPool))

closeMtPool :: MtPool -> IO (Either SfError ())
closeMtPool (MtPool pPool) = statusToEither <$> c_sf_mt_pool_close pPool

-- | Exception-safe bracketed lifecycle for a persistent W-worker 'MtPool'.
-- Always awaits worker quiescence via @sf_mt_pool_close@ before unwinding.
-- Callers MUST NOT allow the 'MtPool' handle to escape the bracket scope; any
-- stale escaped handle fails closed in @libsilverfire@ with @Left SfClosed@
-- via generation-tagged handle validation.
withMtPool
  :: Context
  -> MtPoolLimits
  -> (MtPool -> IO a)
  -> IO (Either SfError a)
withMtPool ctx lim action =
  bracket
    (openMtPool ctx lim)
    (\res -> case res of
      Left _     -> pure ()
      Right pool -> mask_ (void (closeMtPool pool)))
    (\res -> case res of
      Left err   -> pure (Left err)
      Right pool -> Right <$> action pool)

withBytesView :: ByteString -> (SfBytesViewRaw -> IO a) -> IO a
withBytesView bs k
  | BS.null bs = k (SfBytesViewRaw nullPtr 0)
  | otherwise  = BS.useAsCStringLen bs $ \(p, n) ->
      k (SfBytesViewRaw (castPtr p) (fromIntegral n))

withPinnedItems :: [MtVerifyItem] -> ([SfMtVerifyItemRaw] -> IO a) -> IO a
withPinnedItems [] k = k []
withPinnedItems (it : rest) k =
  withBytesView (itemPubkey it) $ \vPub ->
    withBytesView (itemInput it) $ \vInp ->
      withBytesView (itemSignature it) $ \vSig ->
        withPinnedItems rest $ \rawRest ->
          let rawIt = SfMtVerifyItemRaw
                { rawItemProfile = profileToWord32 (itemProfile it)
                , rawItemPubkey  = vPub
                , rawItemInput   = vInp
                , rawItemSig     = vSig
                }
          in k (rawIt : rawRest)

-- | Verify a batch of public items across the persistent worker pool in exact
-- canonical slot order, returning per-slot 'Cip49Outcome's and the W-invariant
-- 'MtBatchReceipt'.
verifyBatch
  :: MtPool
  -> Word64
  -> [MtVerifyItem]
  -> IO (Either SfError ([Cip49Outcome], MtBatchReceipt))
verifyBatch (MtPool pPool) batchId items
  | length items > fromIntegral sfMaxBatchItems = pure (Left SfBadArg)
  | otherwise =
  withPinnedItems items $ \rawItems ->
    let count = length rawItems
        cCount = fromIntegral count :: CSize
    in allocaArray count $ \pItems ->
         allocaArray count $ \pOutcomes ->
           alloca $ \pReceipt -> do
             pokeArray pItems rawItems
             pokeArray pOutcomes (replicate count sfVerifyMalformedInput)
             poke pReceipt (SfMtBatchReceiptRaw 0 0 0 0 0 (-1) BS.empty)
             let itemsPtr    = if count == 0 then nullPtr else pItems
                 outcomesPtr = if count == 0 then nullPtr else pOutcomes
             st <- c_sf_mt_verify_batch
               pPool
               batchId
               itemsPtr
               cCount
               outcomesPtr
               cCount
               pReceipt
             case statusToEither st of
               Left err -> pure (Left err)
               Right () -> do
                 rawOuts <- peekArray count pOutcomes
                 rawRec  <- peek pReceipt
                 case traverse decodeOutcome rawOuts of
                   Left err -> pure (Left err)
                   Right outs ->
                     let firstErr =
                           if rawRecFirstErrorSlot rawRec < 0
                             then Nothing
                             else Just (fromIntegral (rawRecFirstErrorSlot rawRec))
                         receipt = MtBatchReceipt
                           { receiptBatchId         = rawRecBatchId rawRec
                           , receiptEpoch           = rawRecEpoch rawRec
                           , receiptWorkersUsed     = rawRecWorkersUsed rawRec
                           , receiptChunkSize       = rawRecChunkSize rawRec
                           , receiptItemCount       = rawRecItemCount rawRec
                           , receiptFirstErrorSlot  = firstErr
                           , receiptCanonicalDigest = rawRecCanonicalDigest rawRec
                           }
                     in pure (Right (outs, receipt))

cancelBatch :: MtPool -> Word64 -> IO (Either SfError ())
cancelBatch (MtPool pPool) batchId =
  statusToEither <$> c_sf_mt_pool_cancel pPool batchId
