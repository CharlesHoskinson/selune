// Pluggable ESM verifier adapter wrapping `site/ecdsa-lab/ecdsa_mbt.mjs` for
// `MtWebPool` (`verifyModuleUrl`) cross-checks and multicore scaling benchmarks.
// Strictly verify-only, zero SharedArrayBuffer, zero Node-specific custody dependencies.

import { ecdsa_verify_profile } from "../../../site/ecdsa-lab/ecdsa_mbt.mjs";
import {
  MtOpKind,
  bytesToHex,
  decodeVerifyTripleItem,
} from "../host/sfmt_codec.mjs";

const UTF8 = new TextEncoder();
const PAYLOAD_VALID = UTF8.encode("valid");
const PAYLOAD_MALFORMED_ITEM = UTF8.encode("malformed_verify_item");
const PAYLOAD_CIP49_INVALID = UTF8.encode("cip49_invalid");
const PAYLOAD_CIP49_MALFORMED = UTF8.encode("cip49_malformed");
const PAYLOAD_K1_DER_INVALID = UTF8.encode("secp256k1_der_invalid");
const PAYLOAD_K1_DER_MALFORMED = UTF8.encode("secp256k1_der_malformed");
const PAYLOAD_P256_DER_INVALID = UTF8.encode("p256_der_invalid");
const PAYLOAD_P256_DER_MALFORMED = UTF8.encode("p256_der_malformed");

const PROFILE_MAP = new Map([
  [
    MtOpKind.EcdsaSecp256k1Cip49,
    {
      profileId: "Secp256k1Cip49",
      invalidPayload: PAYLOAD_CIP49_INVALID,
      malformedPayload: PAYLOAD_CIP49_MALFORMED,
    },
  ],
  [
    MtOpKind.EcdsaSecp256k1Der,
    {
      profileId: "Secp256k1BitcoinDer",
      invalidPayload: PAYLOAD_K1_DER_INVALID,
      malformedPayload: PAYLOAD_K1_DER_MALFORMED,
    },
  ],
  [
    MtOpKind.EcdsaP256Der,
    {
      profileId: "P256Der",
      invalidPayload: PAYLOAD_P256_DER_INVALID,
      malformedPayload: PAYLOAD_P256_DER_MALFORMED,
    },
  ],
]);

let warmed = false;

export async function warmup() {
  if (warmed) return;
  // Warm both secp256k1 and P-256 verification paths once inside each worker.
  ecdsa_verify_profile(
    "Secp256k1BitcoinDer",
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  );
  ecdsa_verify_profile(
    "P256Der",
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  );
  warmed = true;
}

export function verifyItem(opKind, itemBytes) {
  const entry = PROFILE_MAP.get(opKind);
  if (!entry) {
    return {
      code: 250,
      payload: UTF8.encode(`unsupported_ecdsa_lab_op:${opKind}`),
    };
  }
  let triple;
  try {
    triple = decodeVerifyTripleItem(itemBytes);
  } catch {
    return { code: 251, payload: PAYLOAD_MALFORMED_ITEM };
  }
  const rawJson = ecdsa_verify_profile(
    entry.profileId,
    bytesToHex(triple.pubkey),
    bytesToHex(triple.msgOrDigest),
    bytesToHex(triple.signature),
  );
  // Fast prefix check avoids full JSON.parse overhead while preserving exact outcome mapping.
  if (rawJson.startsWith('{"outcome":"Valid"')) {
    return { code: 0, payload: PAYLOAD_VALID };
  }
  if (rawJson.startsWith('{"outcome":"InvalidSignature"')) {
    return { code: 1, payload: entry.invalidPayload };
  }
  return { code: 2, payload: entry.malformedPayload };
}
