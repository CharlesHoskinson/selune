import {
  MtOpKind,
  SF_ABI_VERSION,
  SF_CAP_CUSTODY_SIGN,
  SfProfile,
  SfVerifyOutcome,
  encodeEcdsaBatchItem,
  getAbiVersion,
  getWebCapabilities,
  openMtPool,
  sha256,
  verifyEcdsa,
  verifyEcdsaBitcoinDer,
  verifyEcdsaCip49,
  verifyEcdsaP256Der,
  verifyEcdsaSecp256k1Der,
  type MtBatchReceipt,
  type VerifyResult,
} from "../index.js";

export async function typecheckSmoke(): Promise<MtBatchReceipt> {
  const abi: 0x00010000 = getAbiVersion();
  const caps: bigint = getWebCapabilities();
  const _noCustody: boolean = (caps & SF_CAP_CUSTODY_SIGN) === 0n;
  const _abiMatch: boolean = abi === SF_ABI_VERSION;
  const digest: Uint8Array = await sha256("test");
  const r1: VerifyResult = verifyEcdsaCip49(new Uint8Array(33), digest, new Uint8Array(64));
  const r2: VerifyResult = verifyEcdsaBitcoinDer(new Uint8Array(33), digest, new Uint8Array(70));
  const r3: VerifyResult = verifyEcdsaSecp256k1Der(new Uint8Array(33), digest, new Uint8Array(70));
  const r4: VerifyResult = verifyEcdsaP256Der(new Uint8Array(33), digest, new Uint8Array(70));
  const r5: VerifyResult = verifyEcdsa(SfProfile.SECP256K1_CIP49, new Uint8Array(33), digest, new Uint8Array(64));
  const _codes: boolean =
    r1.outcomeCode === SfVerifyOutcome.VALID &&
    r2.valid &&
    r3.valid &&
    r4.valid &&
    r5.valid &&
    _noCustody &&
    _abiMatch;
  const item = encodeEcdsaBatchItem(SfProfile.SECP256K1_CIP49, new Uint8Array(33), digest, new Uint8Array(64));
  const pool = await openMtPool({ workers: 2, chunkSize: 8, backend: "wasm-gc", mode: "ecdsa" });
  try {
    return await pool.runEcdsaBatch(MtOpKind.EcdsaSecp256k1Cip49, [item]);
  } finally {
    await pool.close();
  }
}
