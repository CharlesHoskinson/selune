///|
/// Decode a hexadecimal constant with an even number of digits.
fn bytes_from_hex(s : String) -> Bytes {
  let n = s.length() / 2
  let out : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = hex_digit_value(s[2 * i].to_int())
    let lo = hex_digit_value(s[2 * i + 1].to_int())
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// The order `r` of G1, G2 and the target group, as 32 big-endian bytes.
let scalar_r_be : Bytes = bytes_from_hex(
  "73eda753299d7d483339d80809a1d80553bda402fffe5bfeffffffff00000001",
)

///|
let scalar_r : @bigint.BigInt = @bigint.BigInt::from_octets(scalar_r_be)

///|
/// The absolute value of the curve parameter `x = -0xd201000000010000`.
const BLS_X_ABS : UInt64 = 0xd201_0000_0001_0000UL

///|
/// `|x|` as 8 big-endian bytes.
let bls_x_abs_be : Bytes = bytes_from_hex("d201000000010000")
