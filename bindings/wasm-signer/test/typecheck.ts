import {
  ABI_CONSTANTS,
  ApprovalRegistry,
  BrowserHardenedWasmSignerController,
  CustodyMode,
  IsolationPosture,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  SigningError,
  SigningProfile,
  WrappingMethod,
  assertIsolatedSigningAdmitted,
  buildCanonicalTranscript,
  probeIsolationPosture,
  type ApprovedAttempt,
  type CleanupReceipt,
  type ObservedPosture,
  type RegisteredKey,
} from "../index.js";

const key: RegisteredKey = {
  vaultId: "vault-tc",
  keyId: "key-1",
  epoch: 1,
  algorithm: KeyAlgorithm.P256Ecdsa,
  publicKeyHex: "04" + "11".repeat(64),
  allowedProfiles: [SigningProfile.P256TranscriptP1363, SigningProfile.P256TranscriptStrictDer],
  custodyMode: CustodyMode.PersistentOpfs,
  active: true,
  revoked: false,
};

const transcript: Uint8Array = buildCanonicalTranscript({
  algorithm: KeyAlgorithm.P256Ecdsa,
  profile: SigningProfile.P256TranscriptP1363,
  relyingOrigin: "https://dapp.example",
  purpose: "typecheck-fixture",
  payload: new Uint8Array([1, 2, 3]),
});

const _memBytes: 4194304 = ABI_CONSTANTS.WASM_MEMORY_BYTES;
const _boundary: "NonUpgradableEvidence" = NON_UPGRADABLE_BOUNDARIES.process_placement;
const _err: SigningError = new SigningError("ERR_POSTURE_UNAVAILABLE", "test", {
  posture: IsolationPosture.StaticPublicClient,
});
const _wrap: typeof WrappingMethod.WebAuthnPrfV1 = WrappingMethod.WebAuthnPrfV1;
const _reg = new ApprovalRegistry();
const _ctrl = new BrowserHardenedWasmSignerController();

async function _checkPosture(): Promise<ObservedPosture> {
  const posture = await probeIsolationPosture({});
  assertIsolatedSigningAdmitted(posture, { custodyMode: CustodyMode.PersistentOpfs });
  return posture;
}

type _AssertTypes = [typeof key, typeof transcript, typeof _memBytes, typeof _boundary, typeof _err, typeof _wrap, typeof _reg, typeof _ctrl, typeof _checkPosture, ApprovedAttempt, CleanupReceipt];
export type { _AssertTypes };
