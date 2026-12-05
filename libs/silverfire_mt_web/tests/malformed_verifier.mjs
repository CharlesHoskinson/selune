// Adversarial/buggy custom verifier test fixture for Finding #8 regression testing.
// Maps input first-byte selectors to malformed return shapes that MUST NEVER fail open
// as VALID (`code = 0`).

export async function warmup() {}

export function verifyItem(_opKind, itemBytes) {
  const tag = itemBytes.byteLength > 0 ? itemBytes[0] : 255;
  switch (tag) {
    case 0:
      return { code: 0, payload: new Uint8Array([0x01]) }; // legitimate valid control
    case 1:
      return {};
    case 2:
      return false;
    case 3:
      return null;
    case 4:
      return undefined;
    case 5:
      return "0";
    case 6:
      return NaN;
    case 7:
      return { code: "ok" };
    case 8:
      return { code: "0" };
    case 9:
      return { code: NaN };
    case 10:
      return { code: 0.5 };
    case 11:
      return { code: 17 };
    case 12:
      return { code: -1 };
    case 13:
      return { code: 256 };
    case 14:
      return { code: 0, payload: "not-a-uint8array" };
    default:
      return { code: 251, payload: new Uint8Array(0) };
  }
}
