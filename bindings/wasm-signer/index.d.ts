// TypeScript declarations for @selune/wasm-signer (v0.3.1)

export const PROTOCOL_VERSION: 1;
export const ENVELOPE_SCHEMA_VERSION_V1: 1;
export const ENVELOPE_SCHEMA_VERSION_V2: 2;
export const ENVELOPE_SCHEMA_VERSION: 2;
export const ENVELOPE_VERSION: 2;
export const WAL_FORMAT_VERSION: 1;
export const CLEANUP_INVENTORY_VERSION: 1;

export type CustodyModeValue = "PersistentOpfs" | "EphemeralSessionMode";
export const CustodyMode: Readonly<{
  PersistentOpfs: "PersistentOpfs";
  EphemeralSessionMode: "EphemeralSessionMode";
}>;

export type IsolationPostureValue =
  | "StrictTopLevelSigner"
  | "CrossOriginIsolatedFrame"
  | "StaticPublicClient"
  | "Unavailable";
export const IsolationPosture: Readonly<{
  StrictTopLevelSigner: "StrictTopLevelSigner";
  CrossOriginIsolatedFrame: "CrossOriginIsolatedFrame";
  StaticPublicClient: "StaticPublicClient";
  Unavailable: "Unavailable";
}>;

export type KeyAlgorithmValue = "P256Ecdsa" | "Secp256k1Ecdsa" | "Secp256k1Bip340";
export const KeyAlgorithm: Readonly<{
  P256Ecdsa: "P256Ecdsa";
  Secp256k1Ecdsa: "Secp256k1Ecdsa";
  Secp256k1Bip340: "Secp256k1Bip340";
}>;

export type SigningProfileValue =
  | "P256TranscriptP1363"
  | "P256TranscriptStrictDer"
  | "Secp256k1TranscriptP1363"
  | "Secp256k1TranscriptStrictDer"
  | "Secp256k1Cip49Digest"
  | "Bip340Message32";
export const SigningProfile: Readonly<{
  P256TranscriptP1363: "P256TranscriptP1363";
  P256TranscriptStrictDer: "P256TranscriptStrictDer";
  Secp256k1TranscriptP1363: "Secp256k1TranscriptP1363";
  Secp256k1TranscriptStrictDer: "Secp256k1TranscriptStrictDer";
  Secp256k1Cip49Digest: "Secp256k1Cip49Digest";
  Bip340Message32: "Bip340Message32";
}>;

export type WrappingMethodValue = "WebAuthnPrfV1" | "Argon2idV1" | "Pbkdf2Sha256V1";
export const WrappingMethod: Readonly<{
  WebAuthnPrfV1: "WebAuthnPrfV1";
  Argon2idV1: "Argon2idV1";
  Pbkdf2Sha256V1: "Pbkdf2Sha256V1";
}>;

export const ProfileId: Readonly<Record<SigningProfileValue, number>>;
export const ProfileById: Readonly<Record<number, SigningProfileValue>>;
export const ProfileAlgorithm: Readonly<Record<SigningProfileValue, KeyAlgorithmValue>>;

export const ABI_CONSTANTS: Readonly<{
  ABI_VERSION: 1;
  WASM_MEMORY_PAGES: 64;
  WASM_MEMORY_BYTES: 4194304;
  HEAP_START_ADDRESS: 1310720;
  SECRET_ARENA_PTR: 4096;
  SECRET_ARENA_LEN: 8192;
  SECRET_KEY_PTR: 4096;
  SECRET_KEY_LEN: 32;
  ENTROPY_PTR: 4128;
  ENTROPY_LEN: 256;
  SENTINEL_PTR: 4608;
  SENTINEL_LEN: 64;
  ENVELOPE_KEY_PTR: 4736;
  ENVELOPE_KEY_LEN: 32;
  ENVELOPE_IV_PTR: 4800;
  ENVELOPE_IV_LEN: 12;
  ENVELOPE_CT_PTR: 4864;
  ENVELOPE_CT_LEN: 48;
  ENVELOPE_AAD_PTR: 5120;
  ENVELOPE_AAD_MAX: 4096;
  ENVELOPE_SCRATCH_END: 9216;
  PUBKEY_IN_PTR: 12288;
  PUBKEY_IN_MAX_LEN: 65;
  DIGEST_IN_PTR: 12416;
  DIGEST_IN_LEN: 32;
  RAW_SIG_IN_PTR: 12544;
  RAW_SIG_IN_LEN: 64;
  SIG_OUT_PTR: 12672;
  SIG_OUT_MAX_LEN: 128;
  PUBKEY_OUT_PTR: 12800;
  PUBKEY_OUT_MAX_LEN: 65;
  TRANSCRIPT_PTR: 16384;
  MAX_TRANSCRIPT_BYTES: 1048576;
  MAX_ENVELOPE_BYTES: 4096;
  ATTEMPT_FLAG_PREHASH_CAP: 1;
}>;

export const ErrorCode: Readonly<Record<string, string>>;
export const NON_UPGRADABLE_BOUNDARIES: Readonly<{
  process_placement: "NonUpgradableEvidence";
  erasure_beyond_observed_memory: "NonUpgradableEvidence";
  whole_store_freshness: "NonUpgradableEvidence";
  browser_os_integrity: "NonUpgradableEvidence";
  signer_origin_assets: "NonUpgradableEvidence";
  webcrypto_handle_protection: "NonUpgradableEvidence";
  authenticator_semantics: "NonUpgradableEvidence";
  entropy_quality: "NonUpgradableEvidence";
  microarchitectural_leakage: "NonUpgradableEvidence";
}>;

export class SigningError extends Error {
  readonly code: string;
  readonly posture: IsolationPostureValue | null;
  readonly requestId: string | null;
  readonly details: unknown;
  constructor(
    code: string,
    message: string,
    options?: { posture?: IsolationPostureValue | null; requestId?: string | null; details?: unknown }
  );
  toJSON(): {
    ok: false;
    code: string;
    message: string;
    posture: IsolationPostureValue | null;
    requestId: string | null;
    details: unknown;
  };
}

export interface RegisteredKey {
  readonly vaultId?: string;
  readonly keyId: string;
  readonly epoch: number;
  readonly algorithm: KeyAlgorithmValue;
  readonly publicKeyHex: string;
  readonly publicKeyDigestHex?: string;
  readonly allowedProfiles: readonly SigningProfileValue[];
  readonly custodyMode: CustodyModeValue;
  readonly active?: boolean;
  readonly revoked?: boolean;
}

export interface ApprovedAttempt {
  readonly approvalId: string;
  readonly version: 1;
  readonly sessionId: string;
  readonly requestId: string;
  readonly relyingOrigin: string;
  readonly keyId: string;
  readonly keyEpoch: number;
  readonly algorithm: KeyAlgorithmValue;
  readonly profile: SigningProfileValue;
  readonly inputDigestHex: string;
  readonly prehashAuthorized: boolean;
  readonly deadlineMs: number;
}

export interface CleanupReceipt {
  readonly inventoryVersion: 1;
  readonly requestId: string;
  readonly attemptCounter: string | null;
  readonly ephemeralInstanceId: string | null;
  readonly workerId: string;
  readonly wasmSha256: string;
  readonly artifactKind: string;
  readonly glueId: string;
  readonly memoryBytes: 4194304;
  readonly preFallbackSecretOr: 0;
  readonly fullMemoryOr: 0;
  readonly bridgeBuffersCleared: number;
  readonly bridgeBufferReceipts: readonly {
    label: string;
    byteLength: number;
    orReduction: number;
    cleared: boolean;
  }[];
  readonly memoryBoundaryInventory: Readonly<{
    wasmLinearMemoryRange: Readonly<{ base: number; length: number }>;
    wasmSecretArenaRange: Readonly<{ base: number; length: number }>;
    wasmSecretKeyRange: Readonly<{ base: number; length: number }>;
    wasmEntropyRange: Readonly<{ base: number; length: number }>;
    wasmEnvelopeArenaRange: Readonly<{ base: number; length: number }>;
    envelopeUnwrapMode: string;
    envelopeSchemaVersion: 1 | 2 | null;
    migratedFromEnvelopeVersion: 1 | null;
    authenticatedUnwrapCompletedBeforeUse: boolean;
    scalarPlaintextHeldInJs: boolean;
    v1MigrationScalarWipedAndVerified: boolean | null;
    keyEquivalentDekTransitedJs: boolean;
    dekBridgeWipeVerifiedBeforeUnwrap: boolean | null;
    dekResidualBoundary: "WasmSign048ErasureBoundary" | null;
    outputGatePassed: boolean;
    preFallbackSecretOr: 0;
    fullMemoryOr: 0;
    observedBridgeBufferCount: number;
    hostBoundaryNote: string;
  }>;
  readonly erasureBoundary: "NonUpgradableEvidence";
}

export interface ObservedPosture {
  readonly isolation_posture: IsolationPostureValue;
  readonly origin: string | null;
  readonly route: string;
  readonly isTopLevel: boolean;
  readonly openerSevered: boolean;
  readonly isSecureContext: boolean;
  readonly documentCrossOriginIsolated: boolean;
  readonly workerCrossOriginIsolated: boolean;
  readonly workerProbeVerified: boolean;
  readonly originAgentCluster: boolean | null;
  readonly downgradeReasons: readonly string[];
  readonly nonUpgradableEvidence: typeof NON_UPGRADABLE_BOUNDARIES;
  readonly storage: Readonly<{
    opfsAvailable: boolean;
    opfsSyncAccessHandle: boolean;
    webLocksAvailable: boolean;
    persisted: boolean | null;
    persistenceClass: "granted_persistent" | "best_effort";
    persistentCustodyReady: boolean;
    supportedCustodyModes: readonly CustodyModeValue[];
  }>;
  readonly unlock: Readonly<{
    webCryptoP256: boolean;
    webAuthnAvailable: boolean;
    webAuthnPrfSupported: boolean | null;
    passphraseRecoveryRequiresExplicitOptIn: true;
  }>;
}

export function probeIsolationPosture(options?: Record<string, unknown>): Promise<ObservedPosture>;
export function assertIsolatedSigningAdmitted(
  posture: ObservedPosture,
  options?: { allowFramedPublicOnly?: boolean; custodyMode?: CustodyModeValue }
): true;
export function validateTopLevelPolicyHeaders(headers: Record<string, string>): {
  ok: boolean;
  reasons: string[];
  observed?: Record<string, string>;
};
export function validateFramePolicyHeaders(
  headers: Record<string, string>,
  expectedAncestors?: string[]
): { ok: boolean; reasons: string[]; observed?: Record<string, string> };

export function generateRandomId128(cryptoObj?: Crypto): string;
export function validateId128(id: string, label?: string): string;
export function validateOrigin(origin: string, label?: string): string;
export function sha256(bytes: Uint8Array | ArrayBuffer, cryptoObj?: Crypto): Promise<Uint8Array>;
export function buildCanonicalTranscript(args: {
  algorithm: KeyAlgorithmValue;
  profile: SigningProfileValue;
  relyingOrigin: string;
  purpose: string;
  payload: Uint8Array;
}): Uint8Array;

export interface BoundSigningRequest {
  readonly version: 1;
  readonly sessionId: string;
  readonly requestId: string;
  readonly sequence: number;
  readonly relyingOrigin: string;
  readonly keyId: string;
  readonly keyEpoch: number;
  readonly algorithm: KeyAlgorithmValue;
  readonly profile: SigningProfileValue;
  readonly purpose: string;
  readonly prehashAuthorized: boolean;
  readonly deadlineMs: number;
  readonly canonicalInputBytes: Uint8Array;
  readonly inputDigestBytes: Uint8Array;
  readonly inputDigestHex: string;
}

export function validateAndBindSigningRequest(
  rawReq: Record<string, unknown>,
  options?: { nowMs?: number; cryptoObj?: Crypto }
): Promise<BoundSigningRequest>;

export class ApprovalRegistry {
  constructor(cryptoObj?: Crypto);
  issueApproval(
    boundRequest: BoundSigningRequest,
    registeredKey: RegisteredKey,
    options?: { nowMs?: number }
  ): ApprovedAttempt;
  consumeApproval(
    approval: ApprovedAttempt,
    boundRequest: BoundSigningRequest,
    liveKey: RegisteredKey,
    options?: { nowMs?: number }
  ): ApprovedAttempt;
}

export class StrictCrossOriginChannel {
  readonly expectedOrigin: string;
  readonly sessionId: string;
  readonly retired: boolean;
  readonly hasPort: boolean;
  constructor(options: {
    expectedOrigin: string;
    expectedSourceWindow: Window | Record<string, unknown>;
    sessionId: string;
    onMessage?: ((data: Record<string, unknown>) => void) | null;
    onRetired?: ((reason: string) => void) | null;
  });
  validateWindowEvent(event: Record<string, unknown>): Record<string, unknown>;
  bindPortFromBootstrapEvent(event: Record<string, unknown>): MessagePort;
  postToWindow(message: Record<string, unknown>, transfer?: Transferable[]): void;
  postToPort(message: Record<string, unknown>): void;
  retire(reason?: string): void;
}

export function encodePublicHandoffRequest(req: Record<string, unknown>): string;
export function decodePublicHandoffRequest(fragment: string): Record<string, unknown>;
export function encodePublicHandoffResponse(res: Record<string, unknown>): string;
export function decodeAndMatchPublicHandoffResponse(
  fragment: string,
  expectedPending: { sessionId: string; requestId: string; inputDigestHex: string }
): Record<string, unknown>;

export const PINNED_ARGON2ID_PARAMS: Readonly<{
  memoryKiB: 65536;
  passes: 3;
  lanes: 4;
  saltBytes: 16;
  keyBytes: 32;
  version: 0x13;
  type: 2;
}>;
export function validateArgon2idParams(
  params: Record<string, unknown>
): Readonly<{ memoryKiB: number; passes: number; lanes: number; saltBytes: number; keyBytes: number }>;
export function deriveArgon2idKey(
  passphraseBytes: Uint8Array,
  saltBytes: Uint8Array,
  params?: Record<string, unknown>
): Uint8Array;

export const PINNED_PBKDF2_PARAMS: Readonly<{
  hash: "SHA-256";
  iterations: 600000;
  saltBytes: 16;
  keyBits: 256;
}>;
export function derivePassphraseWrappingKey(args: Record<string, unknown>): Promise<{
  wrappingKey: CryptoKey;
  kdfParams: Record<string, unknown>;
}>;
export function sealSecp256k1Envelope(args: Record<string, unknown>): Promise<Record<string, unknown>>;
export function migrateSecp256k1EnvelopeV1ToV2(args: Record<string, unknown>): Promise<{
  readonly envelope: Record<string, unknown>;
  readonly migratedFromVersion: 1;
  readonly migratedToVersion: 2;
  readonly migrationWipeReceipt: {
    label: string;
    byteLength: number;
    orReduction: number;
    cleared: boolean;
  };
}>;
export function unwrapEnvelopeForWasm(args: Record<string, unknown>): Promise<{
  readonly dekLength: number;
  readonly wasmMemoryOffset: number;
  readonly dekWipedAndVerified: boolean;
  readonly dekWipeOrReduction: number;
  readonly iv: Uint8Array;
  readonly ciphertext: Uint8Array;
  readonly aad: Uint8Array;
}>;
export function sealSecp256k1DirectPrfEnvelope(args: Record<string, unknown>): Promise<Record<string, unknown>>;
export function unwrapDirectPrfEnvelopeForWasm(args: Record<string, unknown>): Promise<Record<string, unknown>>;
export function auditSynchronousDekBridgeGate(args?: Record<string, unknown>): Record<string, unknown>;
export function assertExplicitLegacyV1MigrationConsent(args: Record<string, unknown>): void;
export function computeEnvelopeDigest(envelope: Record<string, unknown>): Promise<string>;
export function executeExplicitV1ToV2Migration(args: Record<string, unknown>): Promise<Record<string, unknown>>;
export class InMemoryEnvelopeStore {
  constructor(initial?: Record<string, unknown>);
  [key: string]: unknown;
}
export class OpfsEnvelopeStore {
  constructor(dirHandle: unknown, opts?: Record<string, unknown>);
  [key: string]: unknown;
}
export const WalMigrationPhase: Readonly<Record<string, string>>;
export function openSecp256k1Envelope(args: Record<string, unknown>): Promise<Uint8Array>;

export function evaluateWebAuthnPolicy(args: {
  operation: "create" | "get";
  isTopLevel: boolean;
  permissionsPolicy?: Record<string, unknown>;
  conditional?: boolean;
  hasTransientActivation?: boolean;
}): { admitted: boolean; fallbackToTopLevel: boolean; code?: string; reason: string };
export function verifyWebAuthnPrfAssertion(args: Record<string, unknown>): Promise<{
  verified: true;
  authenticatorKind: "physical" | "simulated_test_boundary";
  signatureVerified: boolean;
  userPresent: boolean;
  userVerified: boolean;
  rpId: string;
  origin: string;
  credentialIdHex: string;
  prfOutput: Uint8Array;
}>;
export function deriveNonExtractableAesKeyFromPrf(args: {
  prfOutput: Uint8Array;
  salt: Uint8Array;
  vaultId: string;
  keyId: string;
  epoch: number;
  cryptoObj?: Crypto;
}): Promise<{ wrappingKey: CryptoKey; prfClearReceipt: Record<string, unknown> }>;

export const WalRecordState: Readonly<{
  InactiveEnrollment: "InactiveEnrollment";
  Active: "Active";
  Reserved: "Reserved";
  Completed: "Completed";
  Revoked: "Revoked";
}>;
export class OpfsDualSlotWal {
  readonly vaultId: string;
  readonly lockName: string;
  readonly fenced: boolean;
  constructor(options: Record<string, unknown>);
  initializeVault(args: Record<string, unknown>): Promise<Record<string, unknown>>;
  recover(options?: Record<string, unknown>): Promise<Record<string, unknown>>;
  activateEnrollment(args: Record<string, unknown>): Promise<Record<string, unknown>>;
  flushRevocation(args: Record<string, unknown>): Promise<Record<string, unknown>>;
}
export class EphemeralSessionCustody {
  readonly custodyMode: "EphemeralSessionMode";
  readonly opfsTouched: boolean;
  readonly indexedDbTouched: boolean;
  constructor(sessionInstanceId: string);
  consumeSingleAttempt(requestId: string): Record<string, unknown>;
}

export function verifyCleanupReceipt(
  receipt: CleanupReceipt,
  expected?: { requestId?: string; wasmSha256?: string; artifactKind?: string; workerId?: string }
): true;
export function executeSingleSigningAttempt(args: Record<string, unknown>): Promise<{
  ok: true;
  requestId: string;
  signature: Uint8Array;
  signatureHex: string;
  publicKeyHex: string;
  cleanupReceipt: CleanupReceipt;
  artifactKind: string;
  custodyMode: CustodyModeValue;
}>;

export const WebAuthnPrfRouteScope: Readonly<{
  Physical: "physical";
  SimulatedTestBoundary: "simulated_test_boundary";
  Unsupported: "unsupported";
}>;
export function evaluateProfilePrfQualification(options?: {
  prfRouteScope?: string;
  requirePhysicalPrf?: boolean;
  liveEnrollmentVerified?: boolean;
  liveReopenVerified?: boolean;
  livePostureStrict?: boolean;
  watReachabilityVerified?: boolean;
}): Readonly<{
  qualified: boolean;
  prfRouteScope: string;
  requirePhysicalPrf: boolean;
  physicalPrfExercised: boolean;
  simulatedOnly: boolean;
  unsupported: boolean;
  evidenceLevel: "L0";
  reasons: readonly string[];
}>;

export const WORKER_CLOSURE_ASSETS: readonly string[];
export const WORKER_ASSET_BUNDLE_SHA256: string;
export const WORKER_ASSET_BUNDLE_TAG: string;
export function validatePinnedWorkerUrl(
  url: URL | string,
  expectedRelPath: string,
  options?: {
    expectedBundleTag?: string;
    baseOrigin?: string | null;
  }
): URL;

export class BrowserStaticPostureProbe {
  readonly probeOnly: true;
  readonly probeWorkerUrl: URL;
  constructor(options?: {
    probeWorkerUrl?: URL | string;
    expectedOrigin?: string;
    workerTimeoutMs?: number;
  });
  dispose(): void;
  probePosture(options?: Record<string, unknown>): Promise<ObservedPosture>;
  enrollPersistentP256(): Promise<never>;
  revokePersistentP256(): Promise<never>;
  executeSigningAttempt(): Promise<never>;
}

export class BrowserHardenedWasmSignerController {
  constructor(options?: {
    signingWorkerUrl?: URL | string;
    p256EnrollWorkerUrl?: URL | string;
    expectedOrigin?: string;
    workerTimeoutMs?: number;
    enableStandbyWorker?: boolean;
  });
  probePosture(options?: Record<string, unknown>): Promise<ObservedPosture>;
  enrollPersistentP256(args: { vaultId: string; keyId: string; epoch?: number }): Promise<Record<string, unknown>>;
  revokePersistentP256(args: {
    vaultId: string;
    keyId: string;
    epoch?: number;
    simulateCrashAfterJournalFlush?: boolean;
  }): Promise<Record<string, unknown>>;
  executeSigningAttempt(args: Record<string, unknown>): Promise<Record<string, unknown>>;
}

export const WASM_ABI_CONTRACT: string;
export const WASM_ARTIFACT_KIND: string;
export const WASM_SHA256: string;
export const WASM_BYTE_LENGTH: number;
export function decodeEmbeddedWasmBytes(): Uint8Array;
