///|
/// Blackbox tri-oracle parity tests embedding ALL 16 vectors from
/// `examples/oracles/ecdsa/frozen-corpus.json` (`10` secp256k1 + `6` secp256r1,
/// OpenSSL 3.6.5 + libgcrypt 1.12.4 + Nettle/Hogweed 4.0) plus RCB Alg 4–9 parity
/// on both real 256-bit curves.

///|
priv struct FrozenVector {
  id : String
  priv_hex : String
  msg_ascii : String
  sha256_hex : String
  pub_compressed_hex : String
  pub_uncompressed_hex : String
  r_hex : String
  s_rfc6979_hex : String
  s_low_hex : String
  s_high_hex : String
  rfc6979_was_high_s : Bool
}

///|
let secp256k1_frozen_vectors : Array[FrozenVector] = [
  {
    id: "k1-priv1-sample",
    priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
    msg_ascii: "sample",
    sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    pub_compressed_hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    pub_uncompressed_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    r_hex: "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
    s_rfc6979_hex: "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    s_low_hex: "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    s_high_hex: "c58718c2700754aab1ec3ef09c6f27e4327f4b5251e62af2874ff72b5f8106ea",
    rfc6979_was_high_s: false,
  },
  {
    id: "k1-priv1-test",
    priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
    msg_ascii: "test",
    sha256_hex: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
    pub_compressed_hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    pub_uncompressed_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    r_hex: "98df3aaed18d1299109e9732e3015f7e68e5d1fdead6924809b410d970a3b0ce",
    s_rfc6979_hex: "3ef15987c6592379baad6392586a382d63952572632fcd951ae75e7471c144c6",
    s_low_hex: "3ef15987c6592379baad6392586a382d63952572632fcd951ae75e7471c144c6",
    s_high_hex: "c10ea67839a6dc8645529c6da795c7d15719b7744c18d2a6a4eb00185e74fc7b",
    rfc6979_was_high_s: false,
  },
  {
    id: "k1-priv1-empty",
    priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
    msg_ascii: "",
    sha256_hex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    pub_compressed_hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    pub_uncompressed_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    r_hex: "77c8d336572f6f466055b5f70f433851f8f535f6c4fc71133a6cfd71079d03b7",
    s_rfc6979_hex: "0ed9f5eb8aa5b266abac35d416c3207e7a538bf5f37649727d7a9823b1069577",
    s_low_hex: "0ed9f5eb8aa5b266abac35d416c3207e7a538bf5f37649727d7a9823b1069577",
    s_high_hex: "f1260a14755a4d995453ca2be93cdf80405b50f0bbd256c94257c6691f2fabca",
    rfc6979_was_high_s: false,
  },
  {
    id: "k1-nminus1-sample",
    priv_hex: "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
    msg_ascii: "sample",
    sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    pub_compressed_hex: "0379be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    pub_uncompressed_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798b7c52588d95c3b9aa25b0403f1eef75702e84bb7597aabe663b82f6f04ef2777",
    r_hex: "cc7c4b3ead174e1dcc27848877adb23e41df74e365f5a8ac7106b930e061f0d2",
    s_rfc6979_hex: "27916deb83f42167970ab2efab2787323875d5e7fbb033dc1950ec2f4869fdba",
    s_low_hex: "27916deb83f42167970ab2efab2787323875d5e7fbb033dc1950ec2f4869fdba",
    s_high_hex: "d86e92147c0bde9868f54d1054d878cc823906feb3986c5fa681725d87cc4387",
    rfc6979_was_high_s: false,
  },
  {
    id: "k1-rfc-seed-sample",
    priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
    msg_ascii: "sample",
    sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    pub_compressed_hex: "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
    pub_uncompressed_hex: "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
    r_hex: "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8",
    s_rfc6979_hex: "530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
    s_low_hex: "530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
    s_high_hex: "acfed74947e3ab778b59cfa26c12f8e213ce8c71d6f03c67ba6575f1cd7695d8",
    rfc6979_was_high_s: false,
  },
  {
    id: "k1-rfc-seed-test",
    priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
    msg_ascii: "test",
    sha256_hex: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
    pub_compressed_hex: "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
    pub_uncompressed_hex: "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
    r_hex: "f2adcea7139057be6409855ee96d008e0e5b5f532333ec17448e26a36f47bcb2",
    s_rfc6979_hex: "570c9d342779b40f513c0d75cbf93e3f3de7b01f6593f17bfc2ee87151414d64",
    s_low_hex: "570c9d342779b40f513c0d75cbf93e3f3de7b01f6593f17bfc2ee87151414d64",
    s_high_hex: "a8f362cbd8864bf0aec3f28a3406c1bf7cc72cc749b4aebfc3a3761b7ef4f3dd",
    rfc6979_was_high_s: false,
  },
  {
    id: "k1-cip49-tx",
    priv_hex: "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
    msg_ascii: "cardano-cip49-plutus-v3-utxo-spend-witness",
    sha256_hex: "eab5bb243eebe84ea6a4a2bdbd43d1a2768512d7f139368708e9873af83ada33",
    pub_compressed_hex: "03580567531f710747180a50c4505d3fa4b7f5f76077646d1558badf4cc51aa7c8",
    pub_uncompressed_hex: "04580567531f710747180a50c4505d3fa4b7f5f76077646d1558badf4cc51aa7c8493b1aee19ad07c23cfe552a955c4c0ff026711814f1c7d2388fd6df2845a789",
    r_hex: "6e935cfaf3bc504d61a3988bf6ab10724109cc8b7d299df608f926bfe6437b60",
    s_rfc6979_hex: "fc7f20c2ba4c7687ba58a1523f8c99e9648c0f1defac3405ca6ece3ba6442f71",
    s_low_hex: "0380df3d45b3897845a75eadc07366155622cdc8bf9c6c35f563905129f211d0",
    s_high_hex: "fc7f20c2ba4c7687ba58a1523f8c99e9648c0f1defac3405ca6ece3ba6442f71",
    rfc6979_was_high_s: true,
  },
  {
    id: "k1-high-bit-priv",
    priv_hex: "8000000000000000000000000000000000000000000000000000000000000001",
    msg_ascii: "boundary-high-bit-scalar",
    sha256_hex: "b15d41969452164925811c8da7b0bdbed68b0db2cf6126e3a48ab9f649779e72",
    pub_compressed_hex: "02885f71c4561e1733119c66fce72d2209771e096a8305ff8fd36a405afbcbbe10",
    pub_uncompressed_hex: "04885f71c4561e1733119c66fce72d2209771e096a8305ff8fd36a405afbcbbe100887d9db657cf382a6fef4f8269fe0f754c3c33a0c5c87b8f4d006db0392d260",
    r_hex: "d1f7eedfaaebaba3cc644cc36882b090ec30c763bb01e05f692de04b6bd8d454",
    s_rfc6979_hex: "f6bccb7d3b6c19c882f3b9e5abdd1d23d2837ba55059428f543492c943b9ab03",
    s_low_hex: "09433482c493e6377d0c461a5422e2dae82b61415eef5dac6b9dcbc38c7c963e",
    s_high_hex: "f6bccb7d3b6c19c882f3b9e5abdd1d23d2837ba55059428f543492c943b9ab03",
    rfc6979_was_high_s: true,
  },
  {
    id: "k1-half-n-priv",
    priv_hex: "7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0",
    msg_ascii: "half-order-scalar-boundary",
    sha256_hex: "0266adf2c4a877d80945ddf5073e2387bc14b30d883843b518a96e5253fd390e",
    pub_compressed_hex: "0300000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c63",
    pub_uncompressed_hex: "0400000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c633f3979bf72ae8202983dc989aec7f2ff2ed91bdd69ce02fc0700ca100e59ddf3",
    r_hex: "c235cc5e5425fc9b7592adfeb4326eb6aa40d5af6facbfec2a7c4e51c73e3179",
    s_rfc6979_hex: "b4d88b27f0619ffe28f06c0f1fd65f2d9b4f0667421c626572dba1d1f4c9033c",
    s_low_hex: "4b2774d80f9e6001d70f93f0e029a0d11f5fd67f6d2c3dd64cf6bcbadb6d3e05",
    s_high_hex: "b4d88b27f0619ffe28f06c0f1fd65f2d9b4f0667421c626572dba1d1f4c9033c",
    rfc6979_was_high_s: true,
  },
  {
    id: "k1-max-carry",
    priv_hex: "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f",
    msg_ascii: "n-minus-2-carry-stress-vector",
    sha256_hex: "44455533a412d2e253f5d7f137ed1e48816fb71c11233c7cd454a560bdb3d92d",
    pub_compressed_hex: "03c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5",
    pub_uncompressed_hex: "04c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5e51e970159c23cc65c3a7be6b99315110809cd9acd992f1edc9bce55af301705",
    r_hex: "2a82d2fe441ea9a50c4038083cf13add8a49f9a941126240cad53cc8278f7c6a",
    s_rfc6979_hex: "0e32697aa471327129451be83ce265164774751848afb0a32f763070a8608964",
    s_low_hex: "0e32697aa471327129451be83ce265164774751848afb0a32f763070a8608964",
    s_high_hex: "f1cd96855b8ecd8ed6bae417c31d9ae8733a67ce6698ef98905c2e1c27d5b7dd",
    rfc6979_was_high_s: false,
  },
]

///|
let secp256r1_frozen_vectors : Array[FrozenVector] = [
  {
    id: "p256-rfc6979-a25-sample",
    priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
    msg_ascii: "sample",
    sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    pub_compressed_hex: "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
    pub_uncompressed_hex: "0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299",
    r_hex: "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
    s_rfc6979_hex: "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
    s_low_hex: "0834e36ad29a83bf2bc9385e491d6099c8fdf9d1ed67aa7ea5f51f93782857a9",
    s_high_hex: "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
    rfc6979_was_high_s: true,
  },
  {
    id: "p256-rfc6979-a25-test",
    priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
    msg_ascii: "test",
    sha256_hex: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
    pub_compressed_hex: "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
    pub_uncompressed_hex: "0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299",
    r_hex: "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
    s_rfc6979_hex: "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    s_low_hex: "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    s_high_hex: "fe60beeb8bd5d4ec42da6d94b639b6ea5dc07c4cd3965338e6f1887217f424ce",
    rfc6979_was_high_s: false,
  },
  {
    id: "p256-priv1-empty",
    priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
    msg_ascii: "",
    sha256_hex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    pub_compressed_hex: "036b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
    pub_uncompressed_hex: "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
    r_hex: "0e69cb117664cedd6734e80151eabd388de266533e163fbe8ea463065c0fd71a",
    s_rfc6979_hex: "c284e67e0baf2cf8e07896a5c5f222cad11e35c997c18c59d79bdbad6881783c",
    s_low_hex: "3d7b1980f450d3081f87695a3a0ddd34ebc8c4e40f56122b1c1def1593e1ad15",
    s_high_hex: "c284e67e0baf2cf8e07896a5c5f222cad11e35c997c18c59d79bdbad6881783c",
    rfc6979_was_high_s: true,
  },
  {
    id: "p256-nminus1-sample",
    priv_hex: "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550",
    msg_ascii: "sample",
    sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    pub_compressed_hex: "026b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
    pub_uncompressed_hex: "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296b01cbd1c01e58065711814b583f061e9d431cca994cea1313449bf97c840ae0a",
    r_hex: "a2e09df104aafc802a50c6684f6db83355a0a2588585a778b311e7e6c7c600ce",
    s_rfc6979_hex: "b783aa569666ddbb05d0a5b9ce18b2757b27e2f6a4b4b1a3e4b4ced21f4174b2",
    s_low_hex: "487c55a869992245fa2f5a4631e74d8a41bf17b70262ece10f04fbf0dd21b09f",
    s_high_hex: "b783aa569666ddbb05d0a5b9ce18b2757b27e2f6a4b4b1a3e4b4ced21f4174b2",
    rfc6979_was_high_s: true,
  },
  {
    id: "p256-fips-custody",
    priv_hex: "1f2e3d4c5b6a798897a6b5c4d3e2f1000112233445566778899aabbccddeeff0",
    msg_ascii: "selune-fips-186-5-custody-transcript",
    sha256_hex: "35aef43d7873eb4606212a9e894d71d0cba088580bba1279364fdd37816cad1d",
    pub_compressed_hex: "03f87cfddcb8d7434d2f23210c28675a4a278e3318b43bafe30a57de683c0a28e2",
    pub_uncompressed_hex: "04f87cfddcb8d7434d2f23210c28675a4a278e3318b43bafe30a57de683c0a28e22159a5abf96848abe655a7b8e5ac6c244eb7be2a6555967d4490b72613f66ed7",
    r_hex: "e34821921376202ea12ebe79ca9f65d376c3b19eecedb7dfd1a7202be0df2cd6",
    s_rfc6979_hex: "131ca35c2072819d37278465ced40f5120f9e71be678e0e2067ca3ffe1bf413e",
    s_low_hex: "131ca35c2072819d37278465ced40f5120f9e71be678e0e2067ca3ffe1bf413e",
    s_high_hex: "ece35ca2df8d7e63c8d87b9a312bf0ae9bed1391c09ebda2ed3d26c31aa3e413",
    rfc6979_was_high_s: false,
  },
  {
    id: "p256-half-n",
    priv_hex: "7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8",
    msg_ascii: "p256-half-order-boundary",
    sha256_hex: "8d3c85757436869faa5101ce93c79506339b2eb5a6242208cd7cf6c19b3a1f3e",
    pub_compressed_hex: "022afa386b3f2bdcdb83f4d83f8fa3874d7b74dcb454bd644fdd6bf3d1f2da8db6",
    pub_uncompressed_hex: "042afa386b3f2bdcdb83f4d83f8fa3874d7b74dcb454bd644fdd6bf3d1f2da8db672184be1caa8563462b536f10852d665ae8a64fdf1eb8d4c946ad589796f729c",
    r_hex: "1d845f8b0dd47f63aa6b2e7d8b646284a9cc00dd790d6eac0efec35a5f352845",
    s_rfc6979_hex: "afa1414877c493336fc1b81f41543159c4e45200f362779380f782ef9ed8fba6",
    s_low_hex: "505ebeb6883b6ccd903e47e0beabcea5f802a8acb3b526f172c247d35d8a29ab",
    s_high_hex: "afa1414877c493336fc1b81f41543159c4e45200f362779380f782ef9ed8fba6",
    rfc6979_was_high_s: true,
  },
]

///|
fn check_frozen_vector(
  curve : @ecdsa_reference_oracle.RefCurve,
  v : FrozenVector,
) -> Unit raise {
  let _ = v.id
  let h1 = @ecdsa_reference_oracle.sha256_utf8(v.msg_ascii)
  assert_eq(@ecdsa_reference_oracle.bytes_to_hex(h1), v.sha256_hex)

  let priv_d = @ecdsa_reference_oracle.hex_to_bigint(v.priv_hex)
  let pub_aff = @ecdsa_reference_oracle.scalar_mul_affine(
    curve,
    priv_d,
    curve.generator(),
  )
  // Also verify RCB projective scalar_mul produces the exact same public key!
  let pub_proj = @ecdsa_reference_oracle.rcb_scalar_mul(
    curve,
    priv_d,
    @ecdsa_reference_oracle.RefProjPoint::from_affine(curve.generator()),
  )
  assert_eq(pub_proj.to_affine(curve), Some(pub_aff))

  let comp = @ecdsa_reference_oracle.encode_compressed(curve, pub_aff).unwrap()
  let uncomp = @ecdsa_reference_oracle.encode_uncompressed(curve, pub_aff).unwrap()
  assert_eq(@ecdsa_reference_oracle.bytes_to_hex(comp), v.pub_compressed_hex)
  assert_eq(@ecdsa_reference_oracle.bytes_to_hex(uncomp), v.pub_uncompressed_hex)
  assert_eq(@ecdsa_reference_oracle.decode_sec1_point(curve, comp), Some(pub_aff))
  assert_eq(@ecdsa_reference_oracle.decode_sec1_point(curve, uncomp), Some(pub_aff))

  // Bit-for-bit RFC 6979 signature parity against OpenSSL 3.6.5 + libgcrypt 1.12.4 + Nettle 4.0
  let sig_raw = @ecdsa_reference_oracle.sign_ref(curve, priv_d, h1, false).unwrap()
  let sig_low = @ecdsa_reference_oracle.sign_ref(curve, priv_d, h1, true).unwrap()
  assert_eq(@ecdsa_reference_oracle.bigint_to_hex(sig_raw.r, 32), v.r_hex)
  assert_eq(
    @ecdsa_reference_oracle.bigint_to_hex(sig_raw.s_rfc6979, 32),
    v.s_rfc6979_hex,
  )
  assert_eq(@ecdsa_reference_oracle.bigint_to_hex(sig_low.s, 32), v.s_low_hex)
  assert_eq(@ecdsa_reference_oracle.bigint_to_hex(sig_raw.s_low, 32), v.s_low_hex)
  assert_eq(
    @ecdsa_reference_oracle.bigint_to_hex(sig_raw.s_high, 32),
    v.s_high_hex,
  )
  assert_eq(sig_raw.was_high_s, v.rfc6979_was_high_s)

  // Verify AllowHighS vs StrictLowS semantics on both low-S and high-S forms
  assert_true(
    @ecdsa_reference_oracle.verify_hash_ref(
      curve,
      pub_aff,
      h1,
      sig_raw.r,
      sig_raw.s_low,
      AllowHighS,
    ),
  )
  assert_true(
    @ecdsa_reference_oracle.verify_hash_ref(
      curve,
      pub_aff,
      h1,
      sig_raw.r,
      sig_raw.s_low,
      StrictLowS,
    ),
  )
  assert_true(
    @ecdsa_reference_oracle.verify_hash_ref(
      curve,
      pub_aff,
      h1,
      sig_raw.r,
      sig_raw.s_high,
      AllowHighS,
    ),
  )
  assert_false(
    @ecdsa_reference_oracle.verify_hash_ref(
      curve,
      pub_aff,
      h1,
      sig_raw.r,
      sig_raw.s_high,
      StrictLowS,
    ),
  )
}

///|
test "frozen-corpus parity: ALL 10 secp256k1 vectors match OpenSSL + libgcrypt bit-for-bit" {
  let c = @ecdsa_reference_oracle.secp256k1()
  assert_eq(secp256k1_frozen_vectors.length(), 10)
  for v in secp256k1_frozen_vectors {
    check_frozen_vector(c, v)
  }
}

///|
test "frozen-corpus parity: ALL 6 secp256r1 vectors (incl. RFC 6979 A.2.5) match OpenSSL + libgcrypt + Nettle bit-for-bit" {
  let c = @ecdsa_reference_oracle.secp256r1()
  assert_eq(secp256r1_frozen_vectors.length(), 6)
  for v in secp256r1_frozen_vectors {
    check_frozen_vector(c, v)
  }
}

///|
test "real curves (secp256k1 & secp256r1): RCB Alg 4-9 corner-case parity against affine (P=Q, P=-Q, P+O, O+O, Z!=1)" {
  for curve in [
    @ecdsa_reference_oracle.secp256k1(),
    @ecdsa_reference_oracle.secp256r1(),
  ] {
    let g = curve.generator()
    let neg_g = @ecdsa_reference_oracle.neg_affine(curve, g)
    let p2 = @ecdsa_reference_oracle.double_affine(curve, g)
    let p3 = @ecdsa_reference_oracle.add_affine(curve, p2, g)
    let pts : Array[@ecdsa_reference_oracle.RefPoint] = [
      Infinity,
      g,
      neg_g,
      p2,
      p3,
      @ecdsa_reference_oracle.neg_affine(curve, p3),
    ]
    let projs : Array[@ecdsa_reference_oracle.RefProjPoint] = []
    for i = 0; i < pts.length(); i = i + 1 {
      let lam = BigInt::from_int(i * 17 + 5)
      let pr = @ecdsa_reference_oracle.RefProjPoint::from_affine(pts[i]).scale(
        curve, lam,
      )
      assert_true(pr.is_valid_on_curve(curve))
      assert_eq(pr.to_affine(curve), Some(pts[i]))
      projs.push(pr)
    }

    // Complete full addition (Alg 7 for secp256k1, Alg 4 for secp256r1) on all 6x6 = 36 pairs
    for i = 0; i < pts.length(); i = i + 1 {
      for j = 0; j < pts.length(); j = j + 1 {
        let expected = @ecdsa_reference_oracle.add_affine(curve, pts[i], pts[j])
        let got = @ecdsa_reference_oracle.rcb_add(curve, projs[i], projs[j])
        assert_true(got.is_valid_on_curve(curve))
        assert_eq(got.to_affine(curve), Some(expected))
      }
    }

    // Complete mixed addition (Alg 8 for secp256k1, Alg 5 for secp256r1) on all finite Q (6x5 = 30 pairs)
    for i = 0; i < pts.length(); i = i + 1 {
      for j = 1; j < pts.length(); j = j + 1 {
        let (qx, qy) = match pts[j] {
          Affine(x, y) => (x, y)
          Infinity => abort("unreachable")
        }
        let expected = @ecdsa_reference_oracle.add_affine(curve, pts[i], pts[j])
        let got = @ecdsa_reference_oracle.rcb_add_mixed(curve, projs[i], qx, qy)
        assert_true(got.is_valid_on_curve(curve))
        assert_eq(got.to_affine(curve), Some(expected))
      }
    }

    // Complete doubling (Alg 9 for secp256k1, Alg 6 for secp256r1) on all 6 points
    for i = 0; i < pts.length(); i = i + 1 {
      let expected = @ecdsa_reference_oracle.double_affine(curve, pts[i])
      let got = @ecdsa_reference_oracle.rcb_double(curve, projs[i])
      assert_true(got.is_valid_on_curve(curve))
      assert_eq(got.to_affine(curve), Some(expected))
    }

    // Also verify real-curve nonce-reuse recovery (both raw and low-S trap!)
    let d = @ecdsa_reference_oracle.hex_to_bigint(
      "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
    )
    let k = @ecdsa_reference_oracle.hex_to_bigint(
      "11223344556677889900aabbccddeeff11223344556677889900aabbccddeeff",
    )
    let q = @ecdsa_reference_oracle.scalar_mul_affine(
      curve,
      d,
      curve.generator(),
    )
    let z1 = @ecdsa_reference_oracle.hash_to_z(
      curve,
      @ecdsa_reference_oracle.sha256_utf8("msg-reuse-1"),
    )
    let z2 = @ecdsa_reference_oracle.hash_to_z(
      curve,
      @ecdsa_reference_oracle.sha256_utf8("msg-reuse-2"),
    )
    let s1 = @ecdsa_reference_oracle.sign_with_k_ref(curve, d, z1, k, true).unwrap()
    let s2 = @ecdsa_reference_oracle.sign_with_k_ref(curve, d, z2, k, true).unwrap()
    assert_eq(s1.r, s2.r)
    let (k_rec, d_rec) = @ecdsa_reference_oracle.recover_verified_priv_from_nonce_reuse(
      curve,
      q,
      z1,
      z2,
      s1.r,
      s1.s,
      s2.s,
    ).unwrap()
    assert_eq(d_rec, d)
    assert_true(k_rec == k || k_rec == curve.n - k)
  }
}
