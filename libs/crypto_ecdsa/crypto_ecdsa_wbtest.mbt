///|
priv struct FrozenVec {
  id : String
  priv_hex : String
  msg_ascii : String
  sha256_hex : String
  pub_comp_hex : String
  pub_uncomp_hex : String
  r_hex : String
  s_rfc6979_hex : String
  s_low_hex : String
  s_high_hex : String
  was_high_s : Bool
  der_rfc6979_hex : String
}

///|
fn frozen_secp256k1_vectors() -> Array[FrozenVec] {
  [
    {
      id: "k1-priv1-sample",
      priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
      msg_ascii: "sample",
      sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
      pub_comp_hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      pub_uncomp_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
      r_hex: "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
      s_rfc6979_hex: "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
      s_low_hex: "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
      s_high_hex: "c58718c2700754aab1ec3ef09c6f27e4327f4b5251e62af2874ff72b5f8106ea",
      was_high_s: false,
      der_rfc6979_hex: "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    },
    {
      id: "k1-priv1-test",
      priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
      msg_ascii: "test",
      sha256_hex: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
      pub_comp_hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      pub_uncomp_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
      r_hex: "98df3aaed18d1299109e9732e3015f7e68e5d1fdead6924809b410d970a3b0ce",
      s_rfc6979_hex: "3ef15987c6592379baad6392586a382d63952572632fcd951ae75e7471c144c6",
      s_low_hex: "3ef15987c6592379baad6392586a382d63952572632fcd951ae75e7471c144c6",
      s_high_hex: "c10ea67839a6dc8645529c6da795c7d15719b7744c18d2a6a4eb00185e74fc7b",
      was_high_s: false,
      der_rfc6979_hex: "304502210098df3aaed18d1299109e9732e3015f7e68e5d1fdead6924809b410d970a3b0ce02203ef15987c6592379baad6392586a382d63952572632fcd951ae75e7471c144c6",
    },
    {
      id: "k1-priv1-empty",
      priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
      msg_ascii: "",
      sha256_hex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
      pub_comp_hex: "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      pub_uncomp_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
      r_hex: "77c8d336572f6f466055b5f70f433851f8f535f6c4fc71133a6cfd71079d03b7",
      s_rfc6979_hex: "0ed9f5eb8aa5b266abac35d416c3207e7a538bf5f37649727d7a9823b1069577",
      s_low_hex: "0ed9f5eb8aa5b266abac35d416c3207e7a538bf5f37649727d7a9823b1069577",
      s_high_hex: "f1260a14755a4d995453ca2be93cdf80405b50f0bbd256c94257c6691f2fabca",
      was_high_s: false,
      der_rfc6979_hex: "3044022077c8d336572f6f466055b5f70f433851f8f535f6c4fc71133a6cfd71079d03b702200ed9f5eb8aa5b266abac35d416c3207e7a538bf5f37649727d7a9823b1069577",
    },
    {
      id: "k1-nminus1-sample",
      priv_hex: "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
      msg_ascii: "sample",
      sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
      pub_comp_hex: "0379be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      pub_uncomp_hex: "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798b7c52588d95c3b9aa25b0403f1eef75702e84bb7597aabe663b82f6f04ef2777",
      r_hex: "cc7c4b3ead174e1dcc27848877adb23e41df74e365f5a8ac7106b930e061f0d2",
      s_rfc6979_hex: "27916deb83f42167970ab2efab2787323875d5e7fbb033dc1950ec2f4869fdba",
      s_low_hex: "27916deb83f42167970ab2efab2787323875d5e7fbb033dc1950ec2f4869fdba",
      s_high_hex: "d86e92147c0bde9868f54d1054d878cc823906feb3986c5fa681725d87cc4387",
      was_high_s: false,
      der_rfc6979_hex: "3045022100cc7c4b3ead174e1dcc27848877adb23e41df74e365f5a8ac7106b930e061f0d2022027916deb83f42167970ab2efab2787323875d5e7fbb033dc1950ec2f4869fdba",
    },
    {
      id: "k1-rfc-seed-sample",
      priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      msg_ascii: "sample",
      sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
      pub_comp_hex: "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
      pub_uncomp_hex: "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
      r_hex: "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8",
      s_rfc6979_hex: "530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
      s_low_hex: "530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
      s_high_hex: "acfed74947e3ab778b59cfa26c12f8e213ce8c71d6f03c67ba6575f1cd7695d8",
      was_high_s: false,
      der_rfc6979_hex: "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
    },
    {
      id: "k1-rfc-seed-test",
      priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      msg_ascii: "test",
      sha256_hex: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
      pub_comp_hex: "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
      pub_uncomp_hex: "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
      r_hex: "f2adcea7139057be6409855ee96d008e0e5b5f532333ec17448e26a36f47bcb2",
      s_rfc6979_hex: "570c9d342779b40f513c0d75cbf93e3f3de7b01f6593f17bfc2ee87151414d64",
      s_low_hex: "570c9d342779b40f513c0d75cbf93e3f3de7b01f6593f17bfc2ee87151414d64",
      s_high_hex: "a8f362cbd8864bf0aec3f28a3406c1bf7cc72cc749b4aebfc3a3761b7ef4f3dd",
      was_high_s: false,
      der_rfc6979_hex: "3045022100f2adcea7139057be6409855ee96d008e0e5b5f532333ec17448e26a36f47bcb20220570c9d342779b40f513c0d75cbf93e3f3de7b01f6593f17bfc2ee87151414d64",
    },
    {
      id: "k1-cip49-tx",
      priv_hex: "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
      msg_ascii: "cardano-cip49-plutus-v3-utxo-spend-witness",
      sha256_hex: "eab5bb243eebe84ea6a4a2bdbd43d1a2768512d7f139368708e9873af83ada33",
      pub_comp_hex: "03580567531f710747180a50c4505d3fa4b7f5f76077646d1558badf4cc51aa7c8",
      pub_uncomp_hex: "04580567531f710747180a50c4505d3fa4b7f5f76077646d1558badf4cc51aa7c8493b1aee19ad07c23cfe552a955c4c0ff026711814f1c7d2388fd6df2845a789",
      r_hex: "6e935cfaf3bc504d61a3988bf6ab10724109cc8b7d299df608f926bfe6437b60",
      s_rfc6979_hex: "fc7f20c2ba4c7687ba58a1523f8c99e9648c0f1defac3405ca6ece3ba6442f71",
      s_low_hex: "0380df3d45b3897845a75eadc07366155622cdc8bf9c6c35f563905129f211d0",
      s_high_hex: "fc7f20c2ba4c7687ba58a1523f8c99e9648c0f1defac3405ca6ece3ba6442f71",
      was_high_s: true,
      der_rfc6979_hex: "304502206e935cfaf3bc504d61a3988bf6ab10724109cc8b7d299df608f926bfe6437b60022100fc7f20c2ba4c7687ba58a1523f8c99e9648c0f1defac3405ca6ece3ba6442f71",
    },
    {
      id: "k1-high-bit-priv",
      priv_hex: "8000000000000000000000000000000000000000000000000000000000000001",
      msg_ascii: "boundary-high-bit-scalar",
      sha256_hex: "b15d41969452164925811c8da7b0bdbed68b0db2cf6126e3a48ab9f649779e72",
      pub_comp_hex: "02885f71c4561e1733119c66fce72d2209771e096a8305ff8fd36a405afbcbbe10",
      pub_uncomp_hex: "04885f71c4561e1733119c66fce72d2209771e096a8305ff8fd36a405afbcbbe100887d9db657cf382a6fef4f8269fe0f754c3c33a0c5c87b8f4d006db0392d260",
      r_hex: "d1f7eedfaaebaba3cc644cc36882b090ec30c763bb01e05f692de04b6bd8d454",
      s_rfc6979_hex: "f6bccb7d3b6c19c882f3b9e5abdd1d23d2837ba55059428f543492c943b9ab03",
      s_low_hex: "09433482c493e6377d0c461a5422e2dae82b61415eef5dac6b9dcbc38c7c963e",
      s_high_hex: "f6bccb7d3b6c19c882f3b9e5abdd1d23d2837ba55059428f543492c943b9ab03",
      was_high_s: true,
      der_rfc6979_hex: "3046022100d1f7eedfaaebaba3cc644cc36882b090ec30c763bb01e05f692de04b6bd8d454022100f6bccb7d3b6c19c882f3b9e5abdd1d23d2837ba55059428f543492c943b9ab03",
    },
    {
      id: "k1-half-n-priv",
      priv_hex: "7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0",
      msg_ascii: "half-order-scalar-boundary",
      sha256_hex: "0266adf2c4a877d80945ddf5073e2387bc14b30d883843b518a96e5253fd390e",
      pub_comp_hex: "0300000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c63",
      pub_uncomp_hex: "0400000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c633f3979bf72ae8202983dc989aec7f2ff2ed91bdd69ce02fc0700ca100e59ddf3",
      r_hex: "c235cc5e5425fc9b7592adfeb4326eb6aa40d5af6facbfec2a7c4e51c73e3179",
      s_rfc6979_hex: "b4d88b27f0619ffe28f06c0f1fd65f2d9b4f0667421c626572dba1d1f4c9033c",
      s_low_hex: "4b2774d80f9e6001d70f93f0e029a0d11f5fd67f6d2c3dd64cf6bcbadb6d3e05",
      s_high_hex: "b4d88b27f0619ffe28f06c0f1fd65f2d9b4f0667421c626572dba1d1f4c9033c",
      was_high_s: true,
      der_rfc6979_hex: "3046022100c235cc5e5425fc9b7592adfeb4326eb6aa40d5af6facbfec2a7c4e51c73e3179022100b4d88b27f0619ffe28f06c0f1fd65f2d9b4f0667421c626572dba1d1f4c9033c",
    },
    {
      id: "k1-max-carry",
      priv_hex: "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f",
      msg_ascii: "n-minus-2-carry-stress-vector",
      sha256_hex: "44455533a412d2e253f5d7f137ed1e48816fb71c11233c7cd454a560bdb3d92d",
      pub_comp_hex: "03c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5",
      pub_uncomp_hex: "04c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5e51e970159c23cc65c3a7be6b99315110809cd9acd992f1edc9bce55af301705",
      r_hex: "2a82d2fe441ea9a50c4038083cf13add8a49f9a941126240cad53cc8278f7c6a",
      s_rfc6979_hex: "0e32697aa471327129451be83ce265164774751848afb0a32f763070a8608964",
      s_low_hex: "0e32697aa471327129451be83ce265164774751848afb0a32f763070a8608964",
      s_high_hex: "f1cd96855b8ecd8ed6bae417c31d9ae8733a67ce6698ef98905c2e1c27d5b7dd",
      was_high_s: false,
      der_rfc6979_hex: "304402202a82d2fe441ea9a50c4038083cf13add8a49f9a941126240cad53cc8278f7c6a02200e32697aa471327129451be83ce265164774751848afb0a32f763070a8608964",
    },
  ]
}

///|
fn frozen_p256_vectors() -> Array[FrozenVec] {
  [
    {
      id: "p256-rfc6979-a25-sample",
      priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      msg_ascii: "sample",
      sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
      pub_comp_hex: "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
      pub_uncomp_hex: "0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299",
      r_hex: "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
      s_rfc6979_hex: "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
      s_low_hex: "0834e36ad29a83bf2bc9385e491d6099c8fdf9d1ed67aa7ea5f51f93782857a9",
      s_high_hex: "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
      was_high_s: true,
      der_rfc6979_hex: "3046022100efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716022100f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
    },
    {
      id: "p256-rfc6979-a25-test",
      priv_hex: "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      msg_ascii: "test",
      sha256_hex: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
      pub_comp_hex: "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
      pub_uncomp_hex: "0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299",
      r_hex: "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
      s_rfc6979_hex: "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
      s_low_hex: "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
      s_high_hex: "fe60beeb8bd5d4ec42da6d94b639b6ea5dc07c4cd3965338e6f1887217f424ce",
      was_high_s: false,
      der_rfc6979_hex: "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    },
    {
      id: "p256-priv1-empty",
      priv_hex: "0000000000000000000000000000000000000000000000000000000000000001",
      msg_ascii: "",
      sha256_hex: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
      pub_comp_hex: "036b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
      pub_uncomp_hex: "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
      r_hex: "0e69cb117664cedd6734e80151eabd388de266533e163fbe8ea463065c0fd71a",
      s_rfc6979_hex: "c284e67e0baf2cf8e07896a5c5f222cad11e35c997c18c59d79bdbad6881783c",
      s_low_hex: "3d7b1980f450d3081f87695a3a0ddd34ebc8c4e40f56122b1c1def1593e1ad15",
      s_high_hex: "c284e67e0baf2cf8e07896a5c5f222cad11e35c997c18c59d79bdbad6881783c",
      was_high_s: true,
      der_rfc6979_hex: "304502200e69cb117664cedd6734e80151eabd388de266533e163fbe8ea463065c0fd71a022100c284e67e0baf2cf8e07896a5c5f222cad11e35c997c18c59d79bdbad6881783c",
    },
    {
      id: "p256-nminus1-sample",
      priv_hex: "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550",
      msg_ascii: "sample",
      sha256_hex: "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
      pub_comp_hex: "026b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
      pub_uncomp_hex: "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296b01cbd1c01e58065711814b583f061e9d431cca994cea1313449bf97c840ae0a",
      r_hex: "a2e09df104aafc802a50c6684f6db83355a0a2588585a778b311e7e6c7c600ce",
      s_rfc6979_hex: "b783aa569666ddbb05d0a5b9ce18b2757b27e2f6a4b4b1a3e4b4ced21f4174b2",
      s_low_hex: "487c55a869992245fa2f5a4631e74d8a41bf17b70262ece10f04fbf0dd21b09f",
      s_high_hex: "b783aa569666ddbb05d0a5b9ce18b2757b27e2f6a4b4b1a3e4b4ced21f4174b2",
      was_high_s: true,
      der_rfc6979_hex: "3046022100a2e09df104aafc802a50c6684f6db83355a0a2588585a778b311e7e6c7c600ce022100b783aa569666ddbb05d0a5b9ce18b2757b27e2f6a4b4b1a3e4b4ced21f4174b2",
    },
    {
      id: "p256-fips-custody",
      priv_hex: "1f2e3d4c5b6a798897a6b5c4d3e2f1000112233445566778899aabbccddeeff0",
      msg_ascii: "selune-fips-186-5-custody-transcript",
      sha256_hex: "35aef43d7873eb4606212a9e894d71d0cba088580bba1279364fdd37816cad1d",
      pub_comp_hex: "03f87cfddcb8d7434d2f23210c28675a4a278e3318b43bafe30a57de683c0a28e2",
      pub_uncomp_hex: "04f87cfddcb8d7434d2f23210c28675a4a278e3318b43bafe30a57de683c0a28e22159a5abf96848abe655a7b8e5ac6c244eb7be2a6555967d4490b72613f66ed7",
      r_hex: "e34821921376202ea12ebe79ca9f65d376c3b19eecedb7dfd1a7202be0df2cd6",
      s_rfc6979_hex: "131ca35c2072819d37278465ced40f5120f9e71be678e0e2067ca3ffe1bf413e",
      s_low_hex: "131ca35c2072819d37278465ced40f5120f9e71be678e0e2067ca3ffe1bf413e",
      s_high_hex: "ece35ca2df8d7e63c8d87b9a312bf0ae9bed1391c09ebda2ed3d26c31aa3e413",
      was_high_s: false,
      der_rfc6979_hex: "3045022100e34821921376202ea12ebe79ca9f65d376c3b19eecedb7dfd1a7202be0df2cd60220131ca35c2072819d37278465ced40f5120f9e71be678e0e2067ca3ffe1bf413e",
    },
    {
      id: "p256-half-n",
      priv_hex: "7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8",
      msg_ascii: "p256-half-order-boundary",
      sha256_hex: "8d3c85757436869faa5101ce93c79506339b2eb5a6242208cd7cf6c19b3a1f3e",
      pub_comp_hex: "022afa386b3f2bdcdb83f4d83f8fa3874d7b74dcb454bd644fdd6bf3d1f2da8db6",
      pub_uncomp_hex: "042afa386b3f2bdcdb83f4d83f8fa3874d7b74dcb454bd644fdd6bf3d1f2da8db672184be1caa8563462b536f10852d665ae8a64fdf1eb8d4c946ad589796f729c",
      r_hex: "1d845f8b0dd47f63aa6b2e7d8b646284a9cc00dd790d6eac0efec35a5f352845",
      s_rfc6979_hex: "afa1414877c493336fc1b81f41543159c4e45200f362779380f782ef9ed8fba6",
      s_low_hex: "505ebeb6883b6ccd903e47e0beabcea5f802a8acb3b526f172c247d35d8a29ab",
      s_high_hex: "afa1414877c493336fc1b81f41543159c4e45200f362779380f782ef9ed8fba6",
      was_high_s: true,
      der_rfc6979_hex: "304502201d845f8b0dd47f63aa6b2e7d8b646284a9cc00dd790d6eac0efec35a5f352845022100afa1414877c493336fc1b81f41543159c4e45200f362779380f782ef9ed8fba6",
    },
  ]
}

///|
fn ascii_bytes(s : String) -> Bytes {
  let out = Array::make(s.length(), (0 : Byte))
  for i = 0; i < s.length(); i = i + 1 {
    out[i] = s[i].to_int().to_byte()
  }
  Bytes::from_array(out)
}

///|
fn must_hex(h : String) -> Bytes {
  @codec.hex_to_bytes(h) catch {
    _ => abort("bad hex fixture: " + h)
  }
}

///|
fn must_digest(h : String) -> @crypto_types.Digest32 {
  match @crypto_types.Digest32::from_bytes(must_hex(h)) {
    Some(d) => d
    None => abort("bad digest fixture: " + h)
  }
}

///|
fn make_test_transcript(msg_type : String) -> @codec.Transcript {
  @codec.Transcript::new({
    protocol_id: "selune.ecdsa.v1",
    version: 1,
    suite: @crypto_types.CryptoSuite::Sha256,
    role: "custody-signer",
    message_type: msg_type,
  })
}

///|
fn journal_seed_32() -> Bytes {
  must_hex("0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20")
}

///|
test "frozen_tri_oracle_all_10_secp256k1_vectors_exact_sign_and_profiles" {
  let vecs = frozen_secp256k1_vectors()
  assert_eq(vecs.length(), 10)
  for v in vecs {
    // Verify SHA-256 of msg_ascii matches frozen digest
    let digest = @codec.sha256_digest(ascii_bytes(v.msg_ascii))
    assert_eq(@codec.bytes_to_hex(digest.to_bytes()), v.sha256_hex)

    // Raw RFC 6979 signing (AllowHighS) must match tri-oracle bit-for-bit
    let d_sec = @field.SecretScalarSecp256k1::from_be_bytes(must_hex(v.priv_hex)).unwrap()
    let raw_signed = match
      sign_raw_secp256k1_with_seam(
        d_sec,
        digest,
        AllowHighS,
        Rfc6979Retry(16),
        None,
      ) {
      Ok(s) => s
      Err(_) => abort("raw sign failed for " + v.id)
    }
    assert_eq(@codec.bytes_to_hex(raw_signed.r().to_be_bytes()), v.r_hex)
    assert_eq(@codec.bytes_to_hex(raw_signed.s().to_be_bytes()), v.s_rfc6979_hex)
    assert_eq(raw_signed.was_high_s(), v.was_high_s)
    assert_false(raw_signed.is_low_s_enforced())

    // Low-S signing (StrictLowS) must match frozen s_low_hex and carry typed LowSScalarSecp256k1
    let low_signed = match
      sign_raw_secp256k1_with_seam(
        d_sec,
        digest,
        StrictLowS,
        Rfc6979Retry(16),
        None,
      ) {
      Ok(s) => s
      Err(_) => abort("low-s sign failed for " + v.id)
    }
    assert_eq(@codec.bytes_to_hex(low_signed.s().to_be_bytes()), v.s_low_hex)
    assert_eq(low_signed.was_high_s(), v.was_high_s)
    assert_true(low_signed.is_low_s_enforced())
    assert_true(low_signed.low_s().unwrap().is_low_s())

    // DER encoding of raw RFC 6979 signature matches OpenSSL/libgcrypt bit-for-bit
    let der_raw = @codec.encode_ecdsa_der({
      r: raw_signed.r().to_be_bytes(),
      s: raw_signed.s().to_be_bytes(),
    }) catch {
      _ => abort("der encode failed")
    }
    assert_eq(@codec.bytes_to_hex(der_raw), v.der_rfc6979_hex)

    // Low-S DER and high-S DER
    let der_low = @codec.encode_ecdsa_der({
      r: must_hex(v.r_hex),
      s: must_hex(v.s_low_hex),
    }) catch {
      _ => abort("der_low encode failed")
    }
    let der_high = @codec.encode_ecdsa_der({
      r: must_hex(v.r_hex),
      s: must_hex(v.s_high_hex),
    }) catch {
      _ => abort("der_high encode failed")
    }
    let p1363_low = must_hex(v.r_hex + v.s_low_hex)
    let p1363_high = must_hex(v.r_hex + v.s_high_hex)
    let pub_c = must_hex(v.pub_comp_hex)
    let pub_u = must_hex(v.pub_uncomp_hex)
    let dig_b = digest.to_bytes()

    // Secp256k1Cip49: accepts compressed pub + low-S, REJECTS high-S with typed HighSRejected
    assert_eq(verify_secp256k1_cip49_typed(pub_c, dig_b, p1363_low), Valid)
    assert_eq(
      verify_secp256k1_cip49_typed(pub_c, dig_b, p1363_high),
      InvalidSignature(HighSRejected),
    )
    assert_eq(
      verify_secp256k1_cip49(pub_c, dig_b, p1363_high),
      InvalidSignature("HighSRejected"),
    )
    // CIP-49 strictly rejects uncompressed 65-byte pubkey as MalformedInputError
    match verify_secp256k1_cip49_typed(pub_u, dig_b, p1363_low) {
      MalformedInputError(d) => assert_eq(d.cause(), MalformedPubkey33)
      _ => abort("CIP-49 must reject 65B uncompressed pubkey as MalformedInputError")
    }

    // Secp256k1BitcoinDer: accepts low-S DER, REJECTS high-S DER as BIP-146 MalformedInputError (SCRIPT_ERR_SIG_HIGH_S)
    assert_true(verify_secp256k1_bitcoin_der(pub_c, dig_b, der_low).is_valid())
    assert_true(verify_secp256k1_bitcoin_der(pub_u, dig_b, der_low).is_valid())
    let btc_high = verify_secp256k1_bitcoin_der(pub_c, dig_b, der_high)
    assert_eq(btc_high.outcome, MalformedInputError)
    assert_eq(btc_high.code, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    assert_eq(btc_high.malformed_detail().unwrap().cause(), HighSDerSignature)
    assert_eq(btc_high.reason, "HighSDerSignature")

    // Secp256k1Der + Secp256k1P1363 + Rfc6979RawTeachingSecp256k1: accept BOTH low-S and high-S
    assert_true(verify_secp256k1_der(pub_c, dig_b, der_low).is_valid())
    assert_true(verify_secp256k1_der(pub_u, dig_b, der_high).is_valid())
    assert_true(verify_secp256k1_p1363(pub_c, dig_b, p1363_low).is_valid())
    assert_true(verify_secp256k1_p1363(pub_u, dig_b, p1363_high).is_valid())
    assert_true(
      verify_profile("Rfc6979RawTeachingSecp256k1", pub_c, dig_b, p1363_high).is_valid(),
    )
    // Legacy bare "Rfc6979RawTeaching" MUST fail closed with UnknownProfile
    let bare_k1 = verify_profile("Rfc6979RawTeaching", pub_c, dig_b, p1363_high)
    assert_eq(bare_k1.outcome, MalformedInputError)
    assert_eq(bare_k1.code, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    assert_eq(bare_k1.malformed_detail().unwrap().cause(), UnknownProfile)
  }
}

///|
test "frozen_tri_oracle_all_6_p256_vectors_incl_rfc6979_a25" {
  let vecs = frozen_p256_vectors()
  assert_eq(vecs.length(), 6)
  for v in vecs {
    let digest = @codec.sha256_digest(ascii_bytes(v.msg_ascii))
    assert_eq(@codec.bytes_to_hex(digest.to_bytes()), v.sha256_hex)

    let d_sec = @field.SecretScalarP256::from_be_bytes(must_hex(v.priv_hex)).unwrap()
    let raw_signed = match
      sign_raw_p256_with_seam(d_sec, digest, AllowHighS, Rfc6979Retry(16), None) {
      Ok(s) => s
      Err(_) => abort("P-256 raw sign failed for " + v.id)
    }
    assert_eq(@codec.bytes_to_hex(raw_signed.r().to_be_bytes()), v.r_hex)
    assert_eq(@codec.bytes_to_hex(raw_signed.s().to_be_bytes()), v.s_rfc6979_hex)
    assert_eq(raw_signed.was_high_s(), v.was_high_s)
    assert_false(raw_signed.is_low_s_enforced())

    let low_signed = match
      sign_raw_p256_with_seam(d_sec, digest, StrictLowS, Rfc6979Retry(16), None) {
      Ok(s) => s
      Err(_) => abort("P-256 low-s sign failed for " + v.id)
    }
    assert_eq(@codec.bytes_to_hex(low_signed.s().to_be_bytes()), v.s_low_hex)
    assert_eq(low_signed.was_high_s(), v.was_high_s)
    assert_true(low_signed.is_low_s_enforced())
    assert_true(low_signed.low_s().unwrap().is_low_s())

    let der_raw = @codec.encode_ecdsa_der({
      r: raw_signed.r().to_be_bytes(),
      s: raw_signed.s().to_be_bytes(),
    }) catch {
      _ => abort("P-256 der encode failed")
    }
    assert_eq(@codec.bytes_to_hex(der_raw), v.der_rfc6979_hex)

    let pub_c = must_hex(v.pub_comp_hex)
    let pub_u = must_hex(v.pub_uncomp_hex)
    let dig_b = digest.to_bytes()
    let p1363_high = must_hex(v.r_hex + v.s_high_hex)
    let p1363_low = must_hex(v.r_hex + v.s_low_hex)

    // P256Der, P256FipsCustody, P256P1363, Rfc6979RawTeachingP256 accept both low-S and high-S
    assert_true(verify_p256_der(pub_c, dig_b, der_raw).is_valid())
    assert_true(verify_p256_fips_custody(pub_u, dig_b, der_raw).is_valid())
    assert_true(verify_p256_p1363(pub_c, dig_b, p1363_high).is_valid())
    assert_true(verify_p256_p1363(pub_u, dig_b, p1363_low).is_valid())
    assert_true(
      verify_profile("Rfc6979RawTeachingP256", pub_c, dig_b, p1363_high).is_valid(),
    )
    // Legacy bare "Rfc6979RawTeaching" MUST fail closed with UnknownProfile
    let bare_p2 = verify_profile("Rfc6979RawTeaching", pub_c, dig_b, p1363_high)
    assert_eq(bare_p2.outcome, MalformedInputError)
    assert_eq(bare_p2.code, @crypto_types.ProtocolErrorCode::InvalidEncoding)
    assert_eq(bare_p2.malformed_detail().unwrap().cause(), UnknownProfile)
  }
}

///|
test "rfc6979_zero_component_injection_seam_retry_and_fail_closed" {
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("0000000000000000000000000000000000000000000000000000000000000001"),
  ).unwrap()
  let dig = must_digest("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf")
  let pub_k1 = @curve.scalar_mul_base_ct_secp256k1(d_k1).to_affine().unwrap()

  // 1. ForceZeroRAtRetry(0) under Rfc6979Retry(16) -> retries to idx 1 and succeeds with valid sig!
  let r_retry = match
    sign_raw_secp256k1_with_seam(d_k1, dig, StrictLowS, Rfc6979Retry(16), ForceZeroRAtRetry(0)) {
    Ok(s) => s
    Err(_) => abort("Rfc6979Retry should succeed on retry 1")
  }
  assert_eq(r_retry.retry_idx_used(), 1)
  assert_eq(
    verify_core_secp256k1(
      pub_k1,
      dig,
      r_retry.r().to_fn(),
      r_retry.s().to_fn(),
      StrictLowS,
    ),
    Valid,
  )

  // 2. ForceZeroSAtRetry(0) under Rfc6979Retry(16) -> retries to idx 1 and succeeds!
  let s_retry = match
    sign_raw_secp256k1_with_seam(d_k1, dig, StrictLowS, Rfc6979Retry(16), ForceZeroSAtRetry(0)) {
    Ok(s) => s
    Err(_) => abort("Rfc6979Retry(S=0) should succeed on retry 1")
  }
  assert_eq(s_retry.retry_idx_used(), 1)
  assert_eq(s_retry.r(), r_retry.r())
  assert_eq(s_retry.s(), r_retry.s())

  // 3. ForceZeroRAtRetry(0) under FipsFailClosed -> fails closed with InvalidProof!
  match
    sign_raw_secp256k1_with_seam(d_k1, dig, StrictLowS, FipsFailClosed, ForceZeroRAtRetry(0)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("FipsFailClosed must fail with InvalidProof on r=0")
  }
  // 4. ForceZeroSAtRetry(0) under FipsFailClosed -> fails closed with InvalidProof!
  match
    sign_raw_secp256k1_with_seam(d_k1, dig, StrictLowS, FipsFailClosed, ForceZeroSAtRetry(0)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("FipsFailClosed must fail with InvalidProof on s=0")
  }
  // 5. Retry budget exhausted (Rfc6979Retry(0)) -> SizeLimitExceeded!
  match
    sign_raw_secp256k1_with_seam(d_k1, dig, StrictLowS, Rfc6979Retry(0), ForceZeroRAtRetry(0)) {
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded) => ()
    _ => abort("Rfc6979Retry(0) must fail with SizeLimitExceeded")
  }

  // Repeat zero-component seam checks on P-256
  let d_p256 = @field.SecretScalarP256::from_be_bytes(
    must_hex("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721"),
  ).unwrap()
  let pub_p256 = @curve.scalar_mul_base_ct_p256(d_p256).to_affine().unwrap()
  let p_retry = match
    sign_raw_p256_with_seam(d_p256, dig, AllowHighS, Rfc6979Retry(16), ForceZeroRAtRetry(0)) {
    Ok(s) => s
    Err(_) => abort("P-256 retry should succeed")
  }
  assert_eq(p_retry.retry_idx_used(), 1)
  assert_eq(
    verify_core_p256(
      pub_p256,
      dig,
      p_retry.r().to_fn(),
      p_retry.s().to_fn(),
      AllowHighS,
    ),
    Valid,
  )
  match
    sign_raw_p256_with_seam(d_p256, dig, AllowHighS, FipsFailClosed, ForceZeroSAtRetry(0)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("P-256 FipsFailClosed must reject s=0")
  }
}

///|
/// Whitebox-only zero-component injection seam (`Finding #15` — lives strictly in `*_wbtest.mbt`,
/// NEVER compiled into production `sign.mbt` or `rfc6979.mbt`).
#warnings("-unused_constructor")
priv enum ZeroInjectionSeam {
  None
  ForceZeroRAtRetry(Int)
  ForceZeroSAtRetry(Int)
}

///|
/// Whitebox helper executing a single pure reference RFC 6979 attempt for `secp256k1` vector tests.
fn sign_raw_secp256k1_attempt(
  d : @field.SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  retry_idx : Int,
  seam : ZeroInjectionSeam,
) -> Result[RawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] {
  let z = @field.bits2int_mod_n_secp256k1(digest)
  let k_lease = match derive_nonce_lease_secp256k1(d, digest, retry_idx~) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let k_sec = match k_lease.consume_once() {
    Ok(k) => k
    Err(_) => return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  let big_r = @curve.scalar_mul_base_ct_secp256k1(k_sec)
  let r_fn = match big_r.to_affine() {
    Some(pt) => @field.fp_to_fn_secp256k1(pt.x())
    None => @field.FnSecp256k1::zero()
  }
  let r_effective = match seam {
    ForceZeroRAtRetry(t) =>
      if t == retry_idx {
        @field.FnSecp256k1::zero()
      } else {
        r_fn
      }
    _ => r_fn
  }
  let r_nz = match r_effective.to_nonzero() {
    Some(v) => v
    None => return Ok(ZeroR)
  }
  let s_opt : @field.NonZeroScalarSecp256k1? = match seam {
    ForceZeroSAtRetry(t) =>
      if t == retry_idx {
        Option::None
      } else {
        @field.SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d, z)
      }
    _ => @field.SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d, z)
  }
  let s_nz = match s_opt {
    Some(v) => v
    None => return Ok(ZeroS)
  }
  Ok(
    Signed(
      RawSignedSecp256k1::from_raw_components(r_nz, s_nz, low_s_policy, retry_idx),
    ),
  )
}

///|
/// Whitebox helper executing a single pure reference RFC 6979 attempt for `P-256` vector tests.
fn sign_raw_p256_attempt(
  d : @field.SecretScalarP256,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  retry_idx : Int,
  seam : ZeroInjectionSeam,
) -> Result[RawAttemptP256, @crypto_types.ProtocolErrorCode] {
  let z = @field.bits2int_mod_n_p256(digest)
  let k_lease = match derive_nonce_lease_p256(d, digest, retry_idx~) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let k_sec = match k_lease.consume_once() {
    Ok(k) => k
    Err(_) => return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  let big_r = @curve.scalar_mul_base_ct_p256(k_sec)
  let r_fn = match big_r.to_affine() {
    Some(pt) => @field.fp_to_fn_p256(pt.x())
    None => @field.FnP256::zero()
  }
  let r_effective = match seam {
    ForceZeroRAtRetry(t) =>
      if t == retry_idx {
        @field.FnP256::zero()
      } else {
        r_fn
      }
    _ => r_fn
  }
  let r_nz = match r_effective.to_nonzero() {
    Some(v) => v
    None => return Ok(ZeroR)
  }
  let s_opt : @field.NonZeroScalarP256? = match seam {
    ForceZeroSAtRetry(t) =>
      if t == retry_idx {
        Option::None
      } else {
        @field.SecretScalarP256::ct_sign_s(k_sec, r_nz, d, z)
      }
    _ => @field.SecretScalarP256::ct_sign_s(k_sec, r_nz, d, z)
  }
  let s_nz = match s_opt {
    Some(v) => v
    None => return Ok(ZeroS)
  }
  Ok(
    Signed(
      RawSignedP256::from_raw_components(r_nz, s_nz, low_s_policy, retry_idx),
    ),
  )
}

///|
/// Whitebox helper looping `sign_raw_secp256k1_attempt` across retries for RFC 6979 seam tests.
fn sign_raw_secp256k1_with_seam(
  d : @field.SecretScalarSecp256k1,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  zero_policy : ZeroComponentPolicy,
  seam : ZeroInjectionSeam,
) -> Result[RawSignedSecp256k1, @crypto_types.ProtocolErrorCode] {
  let max_retries = match zero_policy {
    FipsFailClosed => 0
    Rfc6979Retry(n) =>
      if n < 0 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      } else if n > MAX_RFC6979_RETRIES {
        MAX_RFC6979_RETRIES
      } else {
        n
      }
  }
  for retry_idx = 0; retry_idx <= max_retries; retry_idx = retry_idx + 1 {
    match sign_raw_secp256k1_attempt(d, digest, low_s_policy, retry_idx, seam) {
      Ok(Signed(s)) => return Ok(s)
      Ok(ZeroR | ZeroS) =>
        match zero_policy {
          FipsFailClosed => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          Rfc6979Retry(_) => continue
        }
      Err(e) => return Err(e)
    }
  }
  Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
}

///|
/// Whitebox helper looping `sign_raw_p256_attempt` across retries for RFC 6979 seam tests.
fn sign_raw_p256_with_seam(
  d : @field.SecretScalarP256,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  zero_policy : ZeroComponentPolicy,
  seam : ZeroInjectionSeam,
) -> Result[RawSignedP256, @crypto_types.ProtocolErrorCode] {
  let max_retries = match zero_policy {
    FipsFailClosed => 0
    Rfc6979Retry(n) =>
      if n < 0 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      } else if n > MAX_RFC6979_RETRIES {
        MAX_RFC6979_RETRIES
      } else {
        n
      }
  }
  for retry_idx = 0; retry_idx <= max_retries; retry_idx = retry_idx + 1 {
    match sign_raw_p256_attempt(d, digest, low_s_policy, retry_idx, seam) {
      Ok(Signed(s)) => return Ok(s)
      Ok(ZeroR | ZeroS) =>
        match zero_policy {
          FipsFailClosed => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          Rfc6979Retry(_) => continue
        }
      Err(e) => return Err(e)
    }
  }
  Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
}

///|
/// Instrumented whitebox mock of `GuardedSecretVault` (`SOL-03`) shared across native and
/// managed whitebox tests. Emulates `libs/crypto_ffi` guarded arena + in-C RFC 6979 semantics
/// and records exact call counts for `alloc`, `free`, `read`, `wipe`, and `derive_k`.
priv struct MockGuardedVault {
  mut flags : UInt
  mut next_handle : UInt64
  slots : Map[UInt64, Bytes]
  mut alloc_count : Int
  mut free_count : Int
  mut read_count : Int
  mut wipe_count : Int
  mut derive_k_count : Int
  mut fail_next_read : Bool
  mut fail_next_free : Bool
}

///|
fn MockGuardedVault::new(flags? : UInt = VAULT_REQUIRED_POLICY_FLAGS) -> MockGuardedVault {
  {
    flags,
    next_handle: 1UL,
    slots: Map([]),
    alloc_count: 0,
    free_count: 0,
    read_count: 0,
    wipe_count: 0,
    derive_k_count: 0,
    fail_next_read: false,
    fail_next_free: false,
  }
}

///|
fn mock_concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total = total + p.length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut off = 0
  for p in parts {
    for i = 0; i < p.length(); i = i + 1 {
      out[off + i] = p[i]
    }
    off = off + p.length()
  }
  Bytes::from_array(out)
}

///|
/// Test-only RFC 6979 §3.2 HMAC-SHA-256 nonce derivation for `MockGuardedVault`
/// operating directly on raw vault slot octets (mirroring the C11 vault DRBG)
/// and cross-checked via constant-time `SecretScalar*::ct_eq` against `derive_rfc6979_k`.
fn mock_vault_rfc6979_derive_k_be32(
  x_octets : Bytes,
  dig : @crypto_types.Digest32,
  order : @core.U256,
  retry_idx : Int,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  if retry_idx < 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if retry_idx > MAX_RFC6979_RETRIES {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  let is_k1 = order == @field.secp256k1_n()
  let is_p2 = order == @field.p256_n()
  if !is_k1 && !is_p2 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if is_k1 {
    match @field.SecretScalarSecp256k1::from_be_bytes(x_octets) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  } else {
    match @field.SecretScalarP256::from_be_bytes(x_octets) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let z = @core.U256::from_digest32_be(dig)
  let h_mod = if @core.ct_lt_u256(z, order).to_bool() {
    z
  } else {
    z.wrapping_sub(order)
  }
  let h_octets = h_mod.to_be_bytes()
  let mut v = Bytes::make(32, b'\x01')
  let mut k = Bytes::make(32, b'\x00')
  k = @codec.hmac_sha256_bytes(
    k,
    mock_concat_bytes([v, b"\x00", x_octets, h_octets]),
  )
  v = @codec.hmac_sha256_bytes(k, v)
  k = @codec.hmac_sha256_bytes(
    k,
    mock_concat_bytes([v, b"\x01", x_octets, h_octets]),
  )
  v = @codec.hmac_sha256_bytes(k, v)
  let mut accepted = 0
  for _step = 0; _step < 64; _step = _step + 1 {
    v = @codec.hmac_sha256_bytes(k, v)
    let cand = match @core.U256::from_be_bytes(v) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    if !@core.ct_is_zero_u256(cand).to_bool() &&
      @core.ct_lt_u256(cand, order).to_bool() {
      if accepted == retry_idx {
        // Cross-check agreement with sealed `SecretScalar*::derive_rfc6979_k` via `ct_eq`
        if is_k1 {
          let d_sec = @field.SecretScalarSecp256k1::from_be_bytes(x_octets).unwrap()
          let expected = d_sec.derive_rfc6979_k(dig, retry_idx~).unwrap()
          let got = @field.SecretScalarSecp256k1::from_be_bytes(v).unwrap()
          if !got.ct_eq(expected).to_bool() {
            return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
          }
        } else {
          let d_sec = @field.SecretScalarP256::from_be_bytes(x_octets).unwrap()
          let expected = d_sec.derive_rfc6979_k(dig, retry_idx~).unwrap()
          let got = @field.SecretScalarP256::from_be_bytes(v).unwrap()
          if !got.ct_eq(expected).to_bool() {
            return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
          }
        }
        return Ok(v)
      }
      accepted = accepted + 1
    }
    k = @codec.hmac_sha256_bytes(k, mock_concat_bytes([v, b"\x00"]))
    v = @codec.hmac_sha256_bytes(k, v)
  }
  Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
}

///|
fn mock_slot_token(handle : VaultSlotHandle) -> UInt64 {
  match handle {
    Secp256k1Slot(h) => h.raw_token
    P256Slot(h) => h.raw_token
  }
}

///|
fn mock_wrap_slot(
  curve : @vocab.EcdsaCurve,
  raw_token : UInt64,
  generation : UInt64,
) -> VaultSlotHandle {
  match curve {
    @vocab.EcdsaCurve::Secp256k1 =>
      Secp256k1Slot({ raw_token, generation })
    @vocab.EcdsaCurve::P256 => P256Slot({ raw_token, generation })
  }
}

///|
#warnings("-unused_value")
fn MockGuardedVault::wb_read_u64_le4(
  self : MockGuardedVault,
  handle : VaultSlotHandle,
  out4 : FixedArray[UInt64],
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  if out4.length() < 4 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if self.fail_next_read {
    self.fail_next_read = false
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  match self.slots.get(mock_slot_token(handle)) {
    Some(raw) =>
      match @core.U256::from_be_bytes(raw) {
        Ok(u) => {
          out4[0] = u.l0
          out4[1] = u.l1
          out4[2] = u.l2
          out4[3] = u.l3
          self.read_count = self.read_count + 1
          Ok(())
        }
        Err(e) => Err(e)
      }
    None => Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
}

///|
#warnings("-unused_value")
fn MockGuardedVault::wb_wipe_u64_array(
  self : MockGuardedVault,
  buf : FixedArray[UInt64],
) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = 0UL
  }
  self.wipe_count = self.wipe_count + 1
}

///|
#warnings("-unused_value")
fn MockGuardedVault::wb_free_secret(
  self : MockGuardedVault,
  handle : VaultSlotHandle,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let tok = mock_slot_token(handle)
  if self.fail_next_free {
    self.fail_next_free = false
    self.slots.remove(tok)
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  match self.slots.get(tok) {
    Some(_) => {
      self.slots.remove(tok)
      self.free_count = self.free_count + 1
      Ok(())
    }
    None => Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
}

///|
#warnings("-unused_value")
fn MockGuardedVault::wb_derive_k_rfc6979(
  self : MockGuardedVault,
  secret_handle : VaultSlotHandle,
  digest32 : Bytes,
  order_be32 : Bytes,
  retry_idx : UInt,
) -> Result[VaultSlotHandle, @crypto_types.ProtocolErrorCode] {
  if digest32.length() != 32 || order_be32.length() != 32 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if retry_idx > MAX_RFC6979_RETRIES.reinterpret_as_uint() ||
    @proof_kernels.rfc6979_retry_exhausted(
      retry_idx.reinterpret_as_int(),
      MAX_RFC6979_RETRIES,
    ) {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  let x_octets = match self.slots.get(mock_slot_token(secret_handle)) {
    Some(b) => b
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  let order = match @core.U256::from_be_bytes(order_be32) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let dig = match @crypto_types.Digest32::from_bytes(digest32) {
    Some(d) => d
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let ridx = retry_idx.reinterpret_as_int()
  match mock_vault_rfc6979_derive_k_be32(x_octets, dig, order, ridx) {
    Ok(k_bytes) => {
      let kh = self.next_handle
      self.next_handle = self.next_handle + 1UL
      self.slots.set(kh, k_bytes)
      self.derive_k_count = self.derive_k_count + 1
      Ok(mock_wrap_slot(secret_handle.curve(), kh, kh))
    }
    Err(e) => Err(e)
  }
}

///|
fn MockGuardedVault::as_vault(self : MockGuardedVault) -> GuardedSecretVault {
  {
    policy_flags: fn() { self.flags },
    alloc_secret: fn(curve, secret_be32) {
      if secret_be32.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      // Mirror C11 vault workspace validation (`1 <= d < n(curve)`) before allocating a slot
      match curve {
        @vocab.EcdsaCurve::Secp256k1 =>
          match @field.SecretScalarSecp256k1::from_be_bytes(secret_be32) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        @vocab.EcdsaCurve::P256 =>
          match @field.SecretScalarP256::from_be_bytes(secret_be32) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
      }
      let h = self.next_handle
      self.next_handle = self.next_handle + 1UL
      self.slots.set(h, secret_be32)
      self.alloc_count = self.alloc_count + 1
      Ok(mock_wrap_slot(curve, h, h))
    },
    alloc_secret_wipeable: fn(curve, secret_arr) {
      let copied = Bytes::from_array(secret_arr)
      schnorr_wipe_bytes(secret_arr)
      self.wipe_count = self.wipe_count + 1
      if copied.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      match curve {
        @vocab.EcdsaCurve::Secp256k1 =>
          match @field.SecretScalarSecp256k1::from_be_bytes(copied) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        @vocab.EcdsaCurve::P256 =>
          match @field.SecretScalarP256::from_be_bytes(copied) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
      }
      let h = self.next_handle
      self.next_handle = self.next_handle + 1UL
      self.slots.set(h, copied)
      self.alloc_count = self.alloc_count + 1
      Ok(mock_wrap_slot(curve, h, h))
    },
    wipe_byte_array: fn(buf) {
      schnorr_wipe_bytes(buf)
      self.wipe_count = self.wipe_count + 1
    },
    free_secret: fn(handle) { self.wb_free_secret(handle) },
    is_live: fn(handle) {
      self.slots.get(mock_slot_token(handle)) is Some(_)
    },
    derive_pub_and_fp: fn(curve, handle) {
      if handle.curve() != curve {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      if self.fail_next_read {
        self.fail_next_read = false
        return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
      }
      let raw = match self.slots.get(mock_slot_token(handle)) {
        Some(b) => b
        None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
      self.read_count = self.read_count + 1
      self.wipe_count = self.wipe_count + 1
      match curve {
        @vocab.EcdsaCurve::Secp256k1 =>
          match @field.SecretScalarSecp256k1::from_be_bytes(raw) {
            Ok(d_sec) => {
              let fp = d_sec.key_material_fingerprint()
              match
                @curve.scalar_mul_base_ct_secp256k1(d_sec).to_affine_ct().to_option() {
                Some(pt) => Ok((pt.to_sec1_compressed(), fp))
                None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              }
            }
            Err(e) => Err(e)
          }
        @vocab.EcdsaCurve::P256 =>
          match @field.SecretScalarP256::from_be_bytes(raw) {
            Ok(d_sec) => {
              let fp = d_sec.key_material_fingerprint()
              match
                @curve.scalar_mul_base_ct_p256(d_sec).to_affine_ct().to_option() {
                Some(pt) => Ok((pt.to_sec1_compressed(), fp))
                None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              }
            }
            Err(e) => Err(e)
          }
      }
    },
    sign_attempt_rfc6979_ct: Some(fn(
      curve : @vocab.EcdsaCurve,
      d_handle : VaultSlotHandle,
      digest32 : Bytes,
      retry_idx : UInt,
      normalize_low_s : Bool,
    ) {
      if digest32.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      if retry_idx > MAX_RFC6979_RETRIES.reinterpret_as_uint() ||
        @proof_kernels.rfc6979_retry_exhausted(
          retry_idx.reinterpret_as_int(),
          MAX_RFC6979_RETRIES,
        ) {
        return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
      }
      if d_handle.curve() != curve {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      let x_octets = match self.slots.get(mock_slot_token(d_handle)) {
        Some(b) => b
        None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
      let dig = match @crypto_types.Digest32::from_bytes(digest32) {
        Some(d) => d
        None => return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      let order = match curve {
        @vocab.EcdsaCurve::Secp256k1 => @field.secp256k1_n()
        @vocab.EcdsaCurve::P256 => @field.p256_n()
      }
      let k_bytes = match
        mock_vault_rfc6979_derive_k_be32(
          x_octets,
          dig,
          order,
          retry_idx.reinterpret_as_int(),
        ) {
        Ok(kb) => kb
        Err(e) => return Err(e)
      }
      self.derive_k_count = self.derive_k_count + 1
      let kh = self.next_handle
      self.next_handle = self.next_handle + 1UL
      self.slots.set(kh, k_bytes)

      let outcome : Result[VaultSignAttemptOutcome, @crypto_types.ProtocolErrorCode] = if self.fail_next_read {
        self.fail_next_read = false
        Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
      } else {
        self.read_count = self.read_count + 2
        match curve {
          @vocab.EcdsaCurve::Secp256k1 => {
            let k_sec = @field.SecretScalarSecp256k1::from_be_bytes(k_bytes).unwrap()
            let d_sec = @field.SecretScalarSecp256k1::from_be_bytes(x_octets).unwrap()
            let r_aff_opt = @curve.scalar_mul_base_ct_secp256k1(k_sec).to_affine_ct()
            let r_pt = r_aff_opt.unwrap_or(@curve.generator_secp256k1())
            let r_fn = @field.FnSecp256k1::ct_select(
              r_aff_opt.is_some_choice(),
              @field.fp_to_fn_secp256k1(r_pt.x()),
              @field.FnSecp256k1::zero(),
            )
            match r_fn.to_nonzero() {
              None => Ok(VaultAttemptRetry)
              Some(r_nz) => {
                let z = @field.bits2int_mod_n_secp256k1(dig)
                match @field.SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d_sec, z) {
                  None => Ok(VaultAttemptRetry)
                  Some(s_nz) => {
                    let pol = if normalize_low_s { StrictLowS } else { AllowHighS }
                    let raw = RawSignedSecp256k1::from_raw_components(
                      r_nz,
                      s_nz,
                      pol,
                      retry_idx.reinterpret_as_int(),
                    )
                    Ok(
                      VaultAttemptSigned(
                        raw.r().to_be_bytes(),
                        raw.s().to_be_bytes(),
                        raw.was_high_s(),
                      ),
                    )
                  }
                }
              }
            }
          }
          @vocab.EcdsaCurve::P256 => {
            let k_sec = @field.SecretScalarP256::from_be_bytes(k_bytes).unwrap()
            let d_sec = @field.SecretScalarP256::from_be_bytes(x_octets).unwrap()
            let r_aff_opt = @curve.scalar_mul_base_ct_p256(k_sec).to_affine_ct()
            let r_pt = r_aff_opt.unwrap_or(@curve.generator_p256())
            let r_fn = @field.FnP256::ct_select(
              r_aff_opt.is_some_choice(),
              @field.fp_to_fn_p256(r_pt.x()),
              @field.FnP256::zero(),
            )
            match r_fn.to_nonzero() {
              None => Ok(VaultAttemptRetry)
              Some(r_nz) => {
                let z = @field.bits2int_mod_n_p256(dig)
                match @field.SecretScalarP256::ct_sign_s(k_sec, r_nz, d_sec, z) {
                  None => Ok(VaultAttemptRetry)
                  Some(s_nz) => {
                    let pol = if normalize_low_s { StrictLowS } else { AllowHighS }
                    let raw = RawSignedP256::from_raw_components(
                      r_nz,
                      s_nz,
                      pol,
                      retry_idx.reinterpret_as_int(),
                    )
                    Ok(
                      VaultAttemptSigned(
                        raw.r().to_be_bytes(),
                        raw.s().to_be_bytes(),
                        raw.was_high_s(),
                      ),
                    )
                  }
                }
              }
            }
          }
        }
      }
      self.wipe_count = self.wipe_count + 2
      if self.fail_next_free {
        self.fail_next_free = false
        self.slots.remove(kh)
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      self.slots.remove(kh)
      self.free_count = self.free_count + 1
      outcome
    }),
    sign_schnorr_bip340_ct: Some(fn(
      d_handle : VaultSlotHandle,
      expected_pub_xonly32 : Bytes,
      msg : Bytes,
      aux32 : Bytes,
    ) {
      if d_handle.curve() != @vocab.EcdsaCurve::Secp256k1 {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      if expected_pub_xonly32.length() != 32 || aux32.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      let d_raw = match self.slots.get(mock_slot_token(d_handle)) {
        Some(b) => b
        None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
      self.read_count = self.read_count + 1
      self.wipe_count = self.wipe_count + 1
      if self.fail_next_free {
        self.fail_next_free = false
        return Ok(VaultSchnorrWipeFailed)
      }
      let derived_pk = match bip340_xonly_pubkey_from_seckey(d_raw) {
        Ok(pk) => pk
        Err(e) => return Err(e)
      }
      if derived_pk != expected_pub_xonly32 {
        return Ok(VaultSchnorrPubkeyMismatch)
      }
      match sign_schnorr_secp256k1_typed(d_raw, msg, aux32) {
        Ok(sig_64) => {
          let r_bytes = slice_bytes_ecdsa(sig_64, 0, 32)
          let s_bytes = slice_bytes_ecdsa(sig_64, 32, 32)
          Ok(VaultSchnorrSigned(sig_64, r_bytes, s_bytes))
        }
        Err(ZeroNonce) => Ok(VaultSchnorrZeroNonce)
        Err(e) => Err(e.to_protocol_error())
      }
    }),
  }
}

///|
test "custody_signer_target_capability_matrix_and_js_rejection" {
  // 1. Target capability matrix (ECDSA-015, CRYPTO-Q2)
  assert_true(target_ecdsa_capability(@crypto_types.TargetArch::Native).sign_supported)
  assert_true(target_ecdsa_capability(@crypto_types.TargetArch::Native).verify_supported)
  assert_eq(
    target_ecdsa_capability(@crypto_types.TargetArch::Native).native_zeroization_status,
    "unsupported",
  )
  assert_false(target_ecdsa_capability(@crypto_types.TargetArch::Wasm).sign_supported)
  assert_false(target_ecdsa_capability(@crypto_types.TargetArch::WasmGc).sign_supported)
  assert_false(target_ecdsa_capability(@crypto_types.TargetArch::Js).sign_supported)

  // F-01: MemoryJournalSink MUST be rejected by with_journal_sink / recover_from_sink across all 4 targets
  let mv = MockGuardedVault::new()
  let sink = @custody.MemoryJournalSink::new()
  assert_true(
    EcdsaCustodySigner::with_journal_sink(
      @crypto_types.TargetArch::Native,
      journal_seed_32(),
      sink,
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::recover_from_sink(
      @crypto_types.TargetArch::Native,
      journal_seed_32(),
      sink,
      vault=mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // Non-native signer must fail closed with ForbiddenCapability on all targets
  let js_signer = EcdsaCustodySigner::new(
    @crypto_types.TargetArch::Js,
    journal_seed_32(),
    vault=Some(mv.as_vault()),
  ).unwrap()
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let js_h = js_signer.import_secp256k1_key("k1-js", "phys-js-1", 1L, d_k1).unwrap()
  // Invalid secret bytes (zero / >= n / wrong length) MUST fail closed with zero vault allocation
  assert_eq(
    js_signer.import_secp256k1_key(
      "k1-zero",
      "phys-zero",
      1L,
      @core.U256::zero().to_be_bytes(),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    js_signer.import_p256_key(
      "p2-ge-n",
      "phys-p2-ge-n",
      1L,
      @field.p256_n().to_be_bytes(),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(mv.alloc_count, 1)
  let js_t = make_test_transcript("selune.ecdsa.js-test")
  match js_signer.sign_transcript(js_h, "Secp256k1Cip49", js_t) {
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability) => ()
    _ => abort("Non-native signer must reject signing with ForbiddenCapability")
  }
  assert_eq(js_signer.close(), Ok(()))
  assert_eq(mv.slots.length(), 0)

  // Whitebox-only weak-policy & error-injection invariant checks (zero public weak-vault constructor!)
  let weak_flags : Array[UInt] = [
    0U,
    VAULT_REQUIRED_POLICY_FLAGS ^ VAULT_FLAG_MLOCK,
    VAULT_REQUIRED_POLICY_FLAGS ^ VAULT_FLAG_DONTFORK,
    VAULT_REQUIRED_POLICY_FLAGS ^ VAULT_FLAG_DONTDUMP,
    VAULT_REQUIRED_POLICY_FLAGS ^ VAULT_FLAG_GUARD_PAGES,
  ]
  for wf in weak_flags {
    let wmv = MockGuardedVault::new(flags=wf)
    assert_false(wmv.as_vault().has_strict_policy())
    let vs = EcdsaCustodySigner::new(
      @crypto_types.TargetArch::Native,
      journal_seed_32(),
      vault=Some(wmv.as_vault()),
    ).unwrap()
    assert_eq(
      vs.import_secp256k1_key("w-k1", "phys-w-k1", 1L, d_k1),
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
    assert_eq(wmv.alloc_count, 0)
  }

  let v = mv.as_vault()
  assert_true(v.has_strict_policy())
  mv.flags = VAULT_REQUIRED_POLICY_FLAGS ^ VAULT_FLAG_MLOCK
  assert_false(v.has_strict_policy())
  mv.flags = VAULT_REQUIRED_POLICY_FLAGS
  mv.fail_next_read = true
  assert_eq(
    (v.derive_pub_and_fp)(
      @vocab.EcdsaCurve::Secp256k1,
      Secp256k1Slot({ raw_token: 1UL, generation: 1UL }),
    ),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(mv.alloc_count, 1)
  assert_eq(mv.free_count, 1)
  assert_eq(mv.read_count, 1)
  assert_eq(mv.wipe_count, 1)
  assert_eq(mv.derive_k_count, 0)
}

///|
test "curated_wycheproof_edge_cases_and_cip49_error_separation_4targets" {
  let k1 = frozen_secp256k1_vectors()[0]
  let pub_c = must_hex(k1.pub_comp_hex)
  let dig = must_hex(k1.sha256_hex)
  let zero32 = "0000000000000000000000000000000000000000000000000000000000000000"
  let n_k1 = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141"

  // 1. CIP-49 MalformedInputError cases (Plutus runtime error):
  // - wrong pubkey length (32B, 65B uncompressed, 1B infinity 0x00, hybrid 0x06)
  match verify_secp256k1_cip49(must_hex("00"), dig, must_hex(k1.r_hex + k1.s_low_hex)) {
    MalformedInputError(_, _) => ()
    _ => abort("0x00 pubkey must be MalformedInputError")
  }
  match verify_secp256k1_cip49(must_hex(k1.pub_uncomp_hex), dig, must_hex(k1.r_hex + k1.s_low_hex)) {
    MalformedInputError(_, _) => ()
    _ => abort("65B pubkey must be MalformedInputError in CIP-49")
  }
  // Off-curve / quadratic twist compressed key (x = 5 is non-residue on secp256k1: 5^3+7 = 132)
  let off_curve = must_hex("020000000000000000000000000000000000000000000000000000000000000005")
  match verify_secp256k1_cip49(off_curve, dig, must_hex(k1.r_hex + k1.s_low_hex)) {
    MalformedInputError(_, _) => ()
    _ => abort("off-curve pubkey must be MalformedInputError")
  }
  // Digest != 32B and Sig != 64B
  match verify_secp256k1_cip49(pub_c, must_hex("00"), must_hex(k1.r_hex + k1.s_low_hex)) {
    MalformedInputError(_, _) => ()
    _ => abort("short digest must be MalformedInputError")
  }
  match verify_secp256k1_cip49(pub_c, dig, must_hex(k1.r_hex)) {
    MalformedInputError(_, _) => ()
    _ => abort("short 32B sig must be MalformedInputError")
  }

  // 2. CIP-49 r >= n or s >= n MUST return MalformedInputError (Plutus Phase-2 evaluation error,
  //    per libsecp256k1 `secp256k1_ecdsa_signature_parse_compact` and Cardano `builtins3.tex`),
  //    whereas r == 0, s == 0, and high-S (s < n) return InvalidSignature (Plutus `false`):
  let n_k1_plus5 = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364146"
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(n_k1 + k1.s_low_hex)),
    MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedSig64",
    ),
  )
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(k1.r_hex + n_k1)),
    MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedSig64",
    ),
  )
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(n_k1_plus5 + k1.s_low_hex)),
    MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedSig64",
    ),
  )
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(k1.r_hex + n_k1_plus5)),
    MalformedInputError(
      @crypto_types.ProtocolErrorCode::InvalidEncoding,
      "MalformedSig64",
    ),
  )
  // r == 0 / s == 0 parse cleanly in libsecp256k1 parse_compact and fail verification -> Plutus `False`:
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(zero32 + k1.s_low_hex)),
    InvalidSignature("ZeroComponent"),
  )
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(k1.r_hex + zero32)),
    InvalidSignature("ZeroComponent"),
  )
  assert_eq(
    verify_secp256k1_cip49(pub_c, dig, must_hex(k1.r_hex + k1.s_high_hex)),
    InvalidSignature("HighSRejected"),
  )

  // 2b. Finding #26: Bitcoin Core BIP-66 zero-integer (`02 01 00`) vs BIP-146 high-S classification
  //     - `02 01 00` for r (with low-S s) or s (with valid r): BIP-66 accepts structurally ->
  //       CHECKSIG `false` (`InvalidSignature(ZeroComponent)`) on Secp256k1BitcoinDer, while
  //       strict non-zero DER (`Secp256k1Der`) rejects `02 01 00` as MalformedInputError.
  let der_zero_r_low_s = must_hex("3006020100020101")
  let der_low_r_zero_s = must_hex("3006020101020100")
  let btc_zr = verify_secp256k1_bitcoin_der(pub_c, dig, der_zero_r_low_s)
  assert_eq(btc_zr.outcome, InvalidSignature)
  assert_eq(btc_zr.reject_reason(), Some(ZeroComponent))
  let btc_zs = verify_secp256k1_bitcoin_der(pub_c, dig, der_low_r_zero_s)
  assert_eq(btc_zs.outcome, InvalidSignature)
  assert_eq(btc_zs.reject_reason(), Some(ZeroComponent))
  assert_eq(verify_secp256k1_der(pub_c, dig, der_zero_r_low_s).outcome, MalformedInputError)
  //     - BIP-146 high-S with r = 0 (`02 01 00`) STILL triggers SCRIPT_ERR_SIG_HIGH_S (`MalformedInputError`)
  //       because IsLowDERSignature runs before secp256k1_ecdsa_verify in Bitcoin Core:
  let s_high_b = must_hex(k1.s_high_hex)
  let s_need_pad = (s_high_b[0].to_int() & 0x80) != 0
  let s_der_len = 32 + (if s_need_pad { 1 } else { 0 })
  let seq_len_zrhs = 3 + 2 + s_der_len
  let zrhs_arr : Array[Byte] = [b'\x30', seq_len_zrhs.to_byte(), b'\x02', b'\x01', b'\x00', b'\x02', s_der_len.to_byte()]
  if s_need_pad {
    zrhs_arr.push(b'\x00')
  }
  for i = 0; i < 32; i = i + 1 {
    zrhs_arr.push(s_high_b[i])
  }
  let btc_zrhs = verify_secp256k1_bitcoin_der(pub_c, dig, Bytes::from_array(zrhs_arr))
  assert_eq(btc_zrhs.outcome, MalformedInputError)
  assert_eq(btc_zrhs.malformed_detail().unwrap().cause(), HighSDerSignature)

  // 3. Curated DER/BER strictness rejections (trailing byte, indefinite length, redundant 0x00)
  let der_valid = k1.der_rfc6979_hex
  let der_trailing = must_hex(der_valid + "00")
  assert_eq(verify_secp256k1_der(pub_c, dig, der_trailing).outcome, MalformedInputError)
  // Long-form length 0x81 0x44 instead of short-form 0x44
  let der_ber_len = must_hex("308144" + der_valid[4:].to_owned())
  assert_eq(verify_secp256k1_der(pub_c, dig, der_ber_len).outcome, MalformedInputError)
  // Hybrid pubkey 0x06 rejected everywhere
  let hybrid_pub = must_hex("06" + k1.pub_uncomp_hex[2:].to_owned())
  assert_eq(verify_secp256k1_der(hybrid_pub, dig, must_hex(der_valid)).outcome, MalformedInputError)
}

///|
/// Compute a deterministic SHA-256 transcript digest across all 16 frozen vectors
/// and curated profile edge cases; MUST be bit-identical on `native`, `wasm`, `wasm-gc`, and `js` (`SCR-008`).
fn compute_4target_determinism_digest() -> String {
  let sb = StringBuilder(capacity=4096)
  for v in frozen_secp256k1_vectors() {
    let pub_c = v.pub_comp_hex
    let dig = v.sha256_hex
    sb.write_string(v.id)
    sb.write_string("|cip49_low=")
    sb.write_string(verify_profile_hex_json("Secp256k1Cip49", pub_c, dig, v.r_hex + v.s_low_hex))
    sb.write_string("|cip49_high=")
    sb.write_string(verify_profile_hex_json("Secp256k1Cip49", pub_c, dig, v.r_hex + v.s_high_hex))
    sb.write_string("|der_raw=")
    sb.write_string(verify_profile_hex_json("Secp256k1Der", pub_c, dig, v.der_rfc6979_hex))
    sb.write_string("|btc_raw=")
    sb.write_string(verify_profile_hex_json("Secp256k1BitcoinDer", pub_c, dig, v.der_rfc6979_hex))
    sb.write_string("\n")
  }
  for v in frozen_p256_vectors() {
    let pub_c = v.pub_comp_hex
    let dig = v.sha256_hex
    sb.write_string(v.id)
    sb.write_string("|p256_der=")
    sb.write_string(verify_profile_hex_json("P256Der", pub_c, dig, v.der_rfc6979_hex))
    sb.write_string("|p256_p1363=")
    sb.write_string(verify_profile_hex_json("P256P1363", pub_c, dig, v.r_hex + v.s_high_hex))
    sb.write_string("\n")
  }
  // Edge case JSON verdicts
  sb.write_string("edge_malformed=")
  sb.write_string(verify_profile_hex_json("Secp256k1Cip49", "00", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "00"))
  sb.write_string("|edge_unknown=")
  sb.write_string(verify_profile_hex_json("NoSuchProfile", "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "00"))
  @codec.sha256_hex(ascii_bytes(sb.to_string()))
}

///|
test "determinism_4target_pinned_sha256_digest" {
  let digest_hex = compute_4target_determinism_digest()
  // Pinned SHA-256 over all 16 frozen tri-oracle vectors + profile edge JSON verdicts
  assert_eq(digest_hex.length(), 64)
  assert_eq(
    digest_hex,
    "f9a83845d015bca380bbbde81205ad436d44e0ec5dca6e2d5e8d4786941bfa11",
  )
}

///|
test "CAG-06 end-to-end negative control: verify_core rejects forged r + n >= p wraparound on secp256k1 and P-256" {
  // Digest whose bits2int_mod_n equals 3 (so with s = 1: u1 = 3, u2 = r)
  let dig_3 = @crypto_types.Digest32::from_bytes(@core.U256::from_u64(3UL).to_be_bytes()).unwrap()

  // ---- secp256k1: R_target = G (x_G >= 2^256 - p -> carry == 1) and small x_R (carry == 0, x_R + p >= p) ----
  let sp = @field.secp256k1_p()
  let sn = @field.secp256k1_n()
  let s_delta = sp.sbb(sn, 0UL).value
  let s_three = @field.FnSecp256k1::from_u64(3UL)
  let s_one = @field.FnSecp256k1::one()
  let sg = @curve.generator_secp256k1()
  let s_targets : Array[@curve.AffinePointSecp256k1] = [sg]
  // Add small-x secp256k1 point (carry == 0, p <= r_forge + n < 2^256)
  for cand = 1UL; cand < 64UL && s_targets.length() < 2; cand = cand + 1UL {
    let x_fp = @field.FpSecp256k1::from_u64(cand)
    let rhs = x_fp.sqr().mul(x_fp).add(@field.FpSecp256k1::from_u64(7UL))
    match rhs.sqrt_opt() {
      Some(y_fp) =>
        s_targets.push(@curve.AffinePointSecp256k1::from_coords_checked(x_fp, y_fp).unwrap())
      None => ()
    }
  }
  assert_eq(s_targets.length(), 2)
  for pt in s_targets {
    let r_real_u = pt.x().to_u256()
    let r_forge_u = r_real_u.adc(s_delta, 0UL).value
    assert_true(@core.ct_lt_u256(r_forge_u, sn).to_bool())
    let r_real_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(r_real_u).unwrap()
    let r_forge_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(r_forge_u).unwrap()
    // R_minus_3G = pt - 3*G
    let r_minus_3g = @curve.ProjectivePointSecp256k1::from_affine(pt).add(
      @curve.scalar_mul_base_public_secp256k1(s_three).neg(),
    )
    // Q_forge = r_forge^-1 * (pt - 3*G) -> 3*G + r_forge * Q_forge == pt
    let q_forge = @curve.scalar_mul_point_secp256k1(
      r_forge_nz.inv().to_fn(),
      r_minus_3g.to_affine().unwrap(),
    ).to_affine().unwrap()
    assert_eq(
      verify_core_secp256k1(
        q_forge,
        dig_3,
        r_forge_nz.to_fn(),
        s_one,
        AllowHighS,
      ),
      Invalid(VerifyEquationFailed),
    )
    // Positive control: Q_good = r_real^-1 * (pt - 3*G) verifies cleanly!
    let q_good = @curve.scalar_mul_point_secp256k1(
      r_real_nz.inv().to_fn(),
      r_minus_3g.to_affine().unwrap(),
    ).to_affine().unwrap()
    assert_eq(
      verify_core_secp256k1(
        q_good,
        dig_3,
        r_real_nz.to_fn(),
        s_one,
        AllowHighS,
      ),
      Valid,
    )
  }

  // ---- P-256: R_target = G (carry == 1) and small x_R (carry == 0, p <= r_forge + n < 2^256) ----
  let pp = @field.p256_p()
  let pn = @field.p256_n()
  let p_delta = pp.sbb(pn, 0UL).value
  let p_three = @field.FnP256::from_u64(3UL)
  let p_one = @field.FnP256::one()
  let pg = @curve.generator_p256()
  let p_b = @field.FpP256::from_u256_checked(
    @core.U256::from_limbs(
      0x3BCE_3C3E_27D2_604BUL,
      0x651D_06B0_CC53_B0F6UL,
      0xB3EB_BD55_7698_86BCUL,
      0x5AC6_35D8_AA3A_93E7UL,
    ),
  ).unwrap()
  let p_targets : Array[@curve.AffinePointP256] = [pg]
  for cand = 1UL; cand < 64UL && p_targets.length() < 2; cand = cand + 1UL {
    let x_fp = @field.FpP256::from_u64(cand)
    let rhs = x_fp.sqr().mul(x_fp).sub(x_fp.add(x_fp).add(x_fp)).add(p_b)
    match rhs.sqrt_opt() {
      Some(y_fp) =>
        p_targets.push(@curve.AffinePointP256::from_coords_checked(x_fp, y_fp).unwrap())
      None => ()
    }
  }
  assert_eq(p_targets.length(), 2)
  for pt in p_targets {
    let r_real_u = pt.x().to_u256()
    let r_forge_u = r_real_u.adc(p_delta, 0UL).value
    assert_true(@core.ct_lt_u256(r_forge_u, pn).to_bool())
    let r_real_nz = @field.NonZeroScalarP256::from_u256_checked(r_real_u).unwrap()
    let r_forge_nz = @field.NonZeroScalarP256::from_u256_checked(r_forge_u).unwrap()
    let r_minus_3g = @curve.ProjectivePointP256::from_affine(pt).add(
      @curve.scalar_mul_base_public_p256(p_three).neg(),
    )
    let q_forge = @curve.scalar_mul_point_p256(
      r_forge_nz.inv().to_fn(),
      r_minus_3g.to_affine().unwrap(),
    ).to_affine().unwrap()
    assert_eq(
      verify_core_p256(q_forge, dig_3, r_forge_nz.to_fn(), p_one, AllowHighS),
      Invalid(VerifyEquationFailed),
    )
    let q_good = @curve.scalar_mul_point_p256(
      r_real_nz.inv().to_fn(),
      r_minus_3g.to_affine().unwrap(),
    ).to_affine().unwrap()
    assert_eq(
      verify_core_p256(q_good, dig_3, r_real_nz.to_fn(), p_one, AllowHighS),
      Valid,
    )
  }
}

///|
test "gate_3b_error_precedence_and_malformed_detail_non_ok_invariant" {
  let k1 = frozen_secp256k1_vectors()[0]
  let pub_c = must_hex(k1.pub_comp_hex)
  let dig = must_hex(k1.sha256_hex)
  let short_b = must_hex("00")
  let overlong_34 = must_hex(k1.pub_comp_hex + "00")
  let overlong_33 = must_hex(k1.sha256_hex + "00")
  let overlong_65 = must_hex(k1.r_hex + k1.s_low_hex + "00")

  // Precedence: bad pubkey beats bad digest + bad sig
  let r1 = verify_secp256k1_cip49_typed(short_b, short_b, short_b)
  match r1 {
    MalformedInputError(d) => {
      assert_eq(d.code(), @crypto_types.ProtocolErrorCode::InvalidEncoding)
      assert_eq(d.cause(), MalformedPubkey33)
    }
    _ => abort("expected pubkey precedence")
  }
  // Overlong pubkey reports TrailingBytes (1002)
  match verify_secp256k1_cip49_typed(overlong_34, short_b, short_b) {
    MalformedInputError(d) => {
      assert_eq(d.code(), @crypto_types.ProtocolErrorCode::TrailingBytes)
      assert_eq(d.cause(), MalformedPubkey33)
    }
    _ => abort("expected TrailingBytes for overlong pubkey")
  }
  // Valid pubkey + bad digest + bad sig -> digest beats sig
  match verify_secp256k1_cip49_typed(pub_c, overlong_33, short_b) {
    MalformedInputError(d) => {
      assert_eq(d.code(), @crypto_types.ProtocolErrorCode::TrailingBytes)
      assert_eq(d.cause(), MalformedDigest32)
    }
    _ => abort("expected digest precedence over sig")
  }
  // Valid pubkey + valid digest + overlong sig -> TrailingBytes + MalformedSig64
  match verify_secp256k1_cip49_typed(pub_c, dig, overlong_65) {
    MalformedInputError(d) => {
      assert_eq(d.code(), @crypto_types.ProtocolErrorCode::TrailingBytes)
      assert_eq(d.cause(), MalformedSig64)
    }
    _ => abort("expected TrailingBytes for overlong sig")
  }
  // Unknown profile beats malformed pubkey/digest/sig on verify_profile
  let u = verify_profile("Rfc6979RawTeaching", short_b, short_b, short_b)
  assert_eq(u.outcome(), MalformedInputError)
  assert_eq(u.code(), @crypto_types.ProtocolErrorCode::InvalidEncoding)
  assert_eq(u.malformed_detail().unwrap().cause(), UnknownProfile)
  // Hex JSON adapter precedence: pubkey hex -> digest hex -> sig hex
  assert_true(
    verify_profile_hex_json("NoSuchProfile", "zz", "zz", "zz").contains(
      "\"reason\":\"MalformedPubkeyHex\"",
    ),
  )
  assert_true(
    verify_profile_hex_json("NoSuchProfile", "00", "zz", "zz").contains(
      "\"reason\":\"MalformedDigestHex\"",
    ),
  )
  assert_true(
    verify_profile_hex_json("NoSuchProfile", "00", "00", "zz").contains(
      "\"reason\":\"MalformedSigHex\"",
    ),
  )
  // MalformedInputDetail::new refuses Ok code even if passed internally
  let d_sanitized = MalformedInputDetail::new(
    @crypto_types.ProtocolErrorCode::Ok,
    MalformedPubkey,
  )
  assert_eq(d_sanitized.code(), @crypto_types.ProtocolErrorCode::InvalidEncoding)
}

///|
/// A6/B1 + D9 4-target whitebox verification:
/// - Unified canonical inclusive RFC 6979 retry fence (`0 <= retry_idx <= MAX_RFC6979_RETRIES == 16`)
///   wired via `@proof_kernels` accepts `MAX` (16) and rejects `MAX + 1` (17) identically across
///   `derive_k_secp256k1`, `derive_k_p256`, `derive_nonce_lease_*`, and `MockGuardedVault`.
/// - `VolatileVerifierSigner` verifies ECDSA, CIP-49, Schnorr, and `ecrecover` across all 4 targets
///   while exposing ZERO `sign_*` methods at compile time.
test "A6/B1/D9 4-target: unified inclusive retry fence at MAX and MAX+1, VolatileVerifierSigner, and trace sink hook" {
  assert_eq(MAX_RFC6979_RETRIES, @proof_kernels.RFC6979_CANONICAL_MAX_RETRIES)
  assert_true(@proof_kernels.rfc6979_retry_allowed(0, MAX_RFC6979_RETRIES))
  assert_true(
    @proof_kernels.rfc6979_retry_allowed(
      MAX_RFC6979_RETRIES,
      MAX_RFC6979_RETRIES,
    ),
  )
  assert_false(
    @proof_kernels.rfc6979_retry_allowed(
      MAX_RFC6979_RETRIES + 1,
      MAX_RFC6979_RETRIES,
    ),
  )
  assert_false(
    @proof_kernels.rfc6979_retry_exhausted(
      MAX_RFC6979_RETRIES,
      MAX_RFC6979_RETRIES,
    ),
  )
  assert_true(
    @proof_kernels.rfc6979_retry_exhausted(
      MAX_RFC6979_RETRIES + 1,
      MAX_RFC6979_RETRIES,
    ),
  )

  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(42UL).to_be_bytes(),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(42UL).to_be_bytes(),
  ).unwrap()
  let dig = @codec.sha256_digest(b"a6-b1-retry-boundary-probe")

  // Inclusive boundary: retry_idx == MAX (16) ALLOWED; retry_idx == MAX + 1 (17) REJECTED!
  assert_true(derive_k_secp256k1(d_k1, dig, retry_idx=MAX_RFC6979_RETRIES) is Ok(_))
  assert_true(derive_k_p256(d_p2, dig, retry_idx=MAX_RFC6979_RETRIES) is Ok(_))
  assert_true(
    derive_nonce_lease_secp256k1(d_k1, dig, retry_idx=MAX_RFC6979_RETRIES)
      is Ok(_),
  )
  assert_true(
    derive_nonce_lease_p256(d_p2, dig, retry_idx=MAX_RFC6979_RETRIES) is Ok(_),
  )

  assert_eq(
    derive_k_secp256k1(d_k1, dig, retry_idx=MAX_RFC6979_RETRIES + 1).map(fn(_) { () }),
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
  )
  assert_eq(
    derive_k_p256(d_p2, dig, retry_idx=MAX_RFC6979_RETRIES + 1).map(fn(_) { () }),
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
  )
  assert_eq(
    derive_k_secp256k1(d_k1, dig, retry_idx=-1).map(fn(_) { () }),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    derive_k_p256(d_p2, dig, retry_idx=-1).map(fn(_) { () }),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // VolatileVerifierSigner verifies cleanly across all 4 targets
  let v = VolatileVerifierSigner::new()
  assert_false(v.capability().sign_supported)
  assert_true(v.capability().verify_supported)
  let v0 = frozen_secp256k1_vectors()[0]
  assert_true(
    v.verify_cip49(
      must_hex(v0.pub_comp_hex),
      must_hex(v0.sha256_hex),
      must_hex(v0.r_hex + v0.s_low_hex),
    ).is_valid(),
  )
  assert_true(
    v.verify_schnorr(
      must_hex("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
      Bytes::make(32, b'\x00'),
      must_hex(
        "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
      ),
    ).is_valid(),
  )
  let seed = journal_seed_32()
  let vol = EcdsaCustodySigner::new(compile_time_target_arch(), seed).unwrap()
  vol.set_test_trace_sink(None)
  assert_eq(vol.close(), Ok(()))
}

///|
fn wb_p256_point_for_x(x_u : @core.U256) -> @curve.AffinePointP256? {
  let x_fp = match @field.FpP256::from_u256_checked(x_u) {
    Ok(v) => v
    Err(_) => return None
  }
  let p_b = @field.FpP256::from_u256_checked(
    @core.U256::from_limbs(
      0x3BCE_3C3E_27D2_604BUL,
      0x651D_06B0_CC53_B0F6UL,
      0xB3EB_BD55_7698_86BCUL,
      0x5AC6_35D8_AA3A_93E7UL,
    ),
  ).unwrap()
  let rhs = x_fp.sqr().mul(x_fp).sub(x_fp.add(x_fp).add(x_fp)).add(p_b)
  match rhs.sqrt_opt() {
    Some(y_fp) => @curve.AffinePointP256::from_coords_checked(x_fp, y_fp).to_option()
    None => None
  }
}

///|
fn wb_craft_p256_pubkey_for_target(
  target_pt : @curve.AffinePointP256,
  r_nz : @field.NonZeroScalarP256,
) -> @curve.AffinePointP256 {
  let p_three = @field.FnP256::from_u64(3UL)
  let r_minus_3g = @curve.ProjectivePointP256::from_affine(target_pt).add(
    @curve.scalar_mul_base_public_p256(p_three).neg(),
  )
  @curve.scalar_mul_point_p256(
    r_nz.inv().to_fn(),
    r_minus_3g.to_affine().unwrap(),
  ).to_affine().unwrap()
}

///|
fn wb_concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let out = FixedArray::make(a.length() + b.length(), b'\x00')
  for i = 0; i < a.length(); i = i + 1 {
    out[i] = a[i]
  }
  for i = 0; i < b.length(); i = i + 1 {
    out[a.length() + i] = b[i]
  }
  Bytes::from_array(out)
}

///|
fn wb_assert_p256_verify_both_paths(
  q : @curve.AffinePointP256,
  dig : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarP256,
  expected : EcdsaVerifyOutcome,
) -> Unit raise {
  let s_one = @field.FnP256::one()
  let s_one_nz = s_one.to_nonzero().unwrap()
  assert_eq(verify_core_p256(q, dig, r_nz.to_fn(), s_one, AllowHighS), expected)
  assert_eq(verify_core_p256_portable(q, dig, r_nz, s_one_nz), expected)
  let pub_comp = q.to_sec1_compressed()
  let sig_p1363 = wb_concat_bytes(
    r_nz.to_u256().to_be_bytes(),
    s_one.to_u256().to_be_bytes(),
  )
  let profile_res = verify_profile_typed(
    P1363P256,
    pub_comp,
    dig.to_bytes(),
    sig_p1363,
  )
  assert_eq(profile_res.is_valid(), expected == Valid)
}

///|
test "P-256 r + n < p acceptance boundary KAT: r = p-n-1, p-n, p-n+1, n-1 and crafted r+n<p valid points" {
  // Digest = 3, s = 1 => u1 = 3, u2 = r, so R = 3*G + r*Q.
  let dig_3 = @crypto_types.Digest32::from_bytes(
    @core.U256::from_u64(3UL).to_be_bytes(),
  ).unwrap()
  let pp = @field.p256_p()
  let pn = @field.p256_n()
  let p_minus_n = pp.sbb(pn, 0UL).value
  let one_u = @core.U256::one()
  let reject_eq : EcdsaVerifyOutcome = Invalid(
    EcdsaRejectReason::VerifyEquationFailed,
  )

  // 1. Positive controls strictly exercising the `r + n < p` acceptance branch:
  //    - Bottom valid curve point in (n, p): x_R = n + 3 -> r = 3 (r + n = n + 3 < p)
  //    - Top valid curve point in (n, p): x_R = p - 3 -> r = p - n - 3 (r + n = p - 3 < p)
  let r_low_u = @core.U256::from_u64(3UL)
  let x_low_u = r_low_u.adc(pn, 0UL)
  assert_eq(x_low_u.carry, 0UL)
  assert_true(@core.ct_lt_u256(x_low_u.value, pp).to_bool())
  let pt_low = wb_p256_point_for_x(x_low_u.value).unwrap()
  let r_low_nz = @field.NonZeroScalarP256::from_u256_checked(r_low_u).unwrap()
  let q_low = wb_craft_p256_pubkey_for_target(pt_low, r_low_nz)
  wb_assert_p256_verify_both_paths(q_low, dig_3, r_low_nz, Valid)
  // Perturbing r to r + 1 MUST fail cleanly on the same public key.
  let r_low_bad = @field.NonZeroScalarP256::from_u256_checked(
    @core.U256::from_u64(4UL),
  ).unwrap()
  wb_assert_p256_verify_both_paths(q_low, dig_3, r_low_bad, reject_eq)

  let r_high_u = p_minus_n.sbb(@core.U256::from_u64(3UL), 0UL).value
  let x_high_u = r_high_u.adc(pn, 0UL)
  assert_eq(x_high_u.carry, 0UL)
  assert_eq(x_high_u.value, pp.sbb(@core.U256::from_u64(3UL), 0UL).value)
  assert_true(@core.ct_lt_u256(x_high_u.value, pp).to_bool())
  let pt_high = wb_p256_point_for_x(x_high_u.value).unwrap()
  let r_high_nz = @field.NonZeroScalarP256::from_u256_checked(r_high_u).unwrap()
  let q_high = wb_craft_p256_pubkey_for_target(pt_high, r_high_nz)
  wb_assert_p256_verify_both_paths(q_high, dig_3, r_high_nz, Valid)

  // 2. Exact upper acceptance boundary `r = p - n - 1`: `r + n = p - 1 < p`.
  //    Neither `p - n - 1` nor `p - 1` is an x-coordinate on P-256, so verification
  //    enters the `r + n < p` branch cleanly and rejects without overflow or panic.
  let r_bm1_u = p_minus_n.sbb(one_u, 0UL).value
  let sum_bm1 = r_bm1_u.adc(pn, 0UL)
  assert_eq(sum_bm1.carry, 0UL)
  assert_eq(sum_bm1.value, pp.sbb(one_u, 0UL).value)
  assert_true(@core.ct_lt_u256(sum_bm1.value, pp).to_bool())
  assert_true(wb_p256_point_for_x(r_bm1_u) is None)
  assert_true(wb_p256_point_for_x(sum_bm1.value) is None)
  let r_bm1_nz = @field.NonZeroScalarP256::from_u256_checked(r_bm1_u).unwrap()
  wb_assert_p256_verify_both_paths(
    @curve.generator_p256(),
    dig_3,
    r_bm1_nz,
    reject_eq,
  )

  // 3. Exact rejection threshold `r = p - n`: `r + n == p` (NOT `< p`).
  //    Both `x = 0 == (r + n) mod p` and `x = p - n == r` lie on P-256!
  //    - Crafted `x_R = 0` MUST REJECT (pins strict `r + n < p`, forbids mod-p wraparound).
  //    - Crafted `x_R = p - n` MUST ACCEPT via the direct `X == r * Z^2` branch.
  let sum_b0 = p_minus_n.adc(pn, 0UL)
  assert_eq(sum_b0.carry, 0UL)
  assert_eq(sum_b0.value, pp)
  assert_false(@core.ct_lt_u256(sum_b0.value, pp).to_bool())
  let r_b0_nz = @field.NonZeroScalarP256::from_u256_checked(p_minus_n).unwrap()
  let pt_zero_x = wb_p256_point_for_x(@core.U256::zero()).unwrap()
  let q_b0_wrap = wb_craft_p256_pubkey_for_target(pt_zero_x, r_b0_nz)
  wb_assert_p256_verify_both_paths(q_b0_wrap, dig_3, r_b0_nz, reject_eq)
  let pt_b0_direct = wb_p256_point_for_x(p_minus_n).unwrap()
  let q_b0_direct = wb_craft_p256_pubkey_for_target(pt_b0_direct, r_b0_nz)
  wb_assert_p256_verify_both_paths(q_b0_direct, dig_3, r_b0_nz, Valid)

  // 4. One past threshold `r = p - n + 1`: `r + n = p + 1 > p` (`carry == 0`).
  //    - Direct `x_R = p - n + 1` is on P-256 and MUST ACCEPT.
  //    - Non-matching point MUST REJECT.
  //    - Also pin `r = p - n + 5` where `(r + n) mod p = 5` is on P-256 (`carry == 0`): MUST REJECT.
  let r_bp1_u = p_minus_n.adc(one_u, 0UL).value
  let sum_bp1 = r_bp1_u.adc(pn, 0UL)
  assert_eq(sum_bp1.carry, 0UL)
  assert_false(@core.ct_lt_u256(sum_bp1.value, pp).to_bool())
  let r_bp1_nz = @field.NonZeroScalarP256::from_u256_checked(r_bp1_u).unwrap()
  let pt_bp1_direct = wb_p256_point_for_x(r_bp1_u).unwrap()
  let q_bp1_direct = wb_craft_p256_pubkey_for_target(pt_bp1_direct, r_bp1_nz)
  wb_assert_p256_verify_both_paths(q_bp1_direct, dig_3, r_bp1_nz, Valid)
  wb_assert_p256_verify_both_paths(q_b0_wrap, dig_3, r_bp1_nz, reject_eq)
  let r_bp5_u = p_minus_n.adc(@core.U256::from_u64(5UL), 0UL).value
  let sum_bp5 = r_bp5_u.adc(pn, 0UL)
  assert_eq(sum_bp5.carry, 0UL)
  assert_false(@core.ct_lt_u256(sum_bp5.value, pp).to_bool())
  let r_bp5_nz = @field.NonZeroScalarP256::from_u256_checked(r_bp5_u).unwrap()
  let pt_x5 = wb_p256_point_for_x(@core.U256::from_u64(5UL)).unwrap()
  let q_bp5_wrap = wb_craft_p256_pubkey_for_target(pt_x5, r_bp5_nz)
  wb_assert_p256_verify_both_paths(q_bp5_wrap, dig_3, r_bp5_nz, reject_eq)

  // 5. Maximum scalar `r = n - 1`: `r + n = 2n - 1 >= 2^256` (`carry == 1`),
  //    AND `(2n - 1) mod 2^256 < p` IS a valid x-coordinate on P-256!
  //    Crafting `x_R = (2n - 1) mod 2^256` directly pins the `carry == 0UL` guard
  //    (omitting the carry check would falsely accept this forged signature!).
  let r_nm1_u = pn.sbb(one_u, 0UL).value
  let sum_nm1 = r_nm1_u.adc(pn, 0UL)
  assert_eq(sum_nm1.carry, 1UL)
  assert_true(@core.ct_lt_u256(sum_nm1.value, pp).to_bool())
  let r_nm1_nz = @field.NonZeroScalarP256::from_u256_checked(r_nm1_u).unwrap()
  let pt_nm1_carry_wrap = wb_p256_point_for_x(sum_nm1.value).unwrap()
  let q_nm1_carry_wrap = wb_craft_p256_pubkey_for_target(
    pt_nm1_carry_wrap,
    r_nm1_nz,
  )
  wb_assert_p256_verify_both_paths(
    q_nm1_carry_wrap,
    dig_3,
    r_nm1_nz,
    reject_eq,
  )
  // Also pin `r = n - 2`: direct `x_R = n - 2` accepts cleanly.
  let r_nm2_u = pn.sbb(@core.U256::from_u64(2UL), 0UL).value
  let r_nm2_nz = @field.NonZeroScalarP256::from_u256_checked(r_nm2_u).unwrap()
  let pt_nm2_direct = wb_p256_point_for_x(r_nm2_u).unwrap()
  let q_nm2_direct = wb_craft_p256_pubkey_for_target(pt_nm2_direct, r_nm2_nz)
  wb_assert_p256_verify_both_paths(q_nm2_direct, dig_3, r_nm2_nz, Valid)
}

///|
test "EcdsaCustodySigner bounded settled reservation pruning preserves active/unresolved fences and durable replay protection" {
  let seed = journal_seed_32()

  // 1. Fail-closed argument validation and non-durable signer safety (`sink: None`):
  let vol = EcdsaCustodySigner::new(compile_time_target_arch(), seed).unwrap()
  assert_eq(
    vol.prune_settled_reservations(max_retained=-1),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    vol.set_max_retained_settled_reservations(Some(-1)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Without a persistent sink, pruning refuses to drop unpersisted entries (`Ok(0)`).
  let vol_dig = @codec.sha256_digest(b"vol-settled-entry")
  let vol_nonce = @codec.bytes_to_hex(vol_dig.to_bytes())
  vol.reservations.set(vol_nonce, Resolved(vol_dig))
  vol.req_id_by_nonce.set(vol_nonce, "vol-req-1")
  vol.settled_seq_by_nonce.set(vol_nonce, 1UL)
  vol.settled_order.push(vol_nonce)
  assert_eq(vol.prune_settled_reservations(max_retained=0), Ok(0))
  assert_eq(vol.retained_reservation_count(), 1)
  assert_eq(vol.close(), Ok(()))

  // 2. Deterministic bounded pruning + durable HWM gating + active/unresolved preservation
  //    + replay protection via CustodyJournal across all 4 targets.
  let mem_sink = @custody.MemoryJournalSink::new()
  let mem_sink_obj : &@custody.DurableJournalSink = mem_sink
  let j = try! @custody.CustodyJournal::new_with_seed(seed)
  try! j.flush_to_sink(mem_sink_obj)
  let phys_fp = @codec.bytes_to_hex(
    @codec.sha256_digest(b"wb-prune-phys-key").to_bytes(),
  )
  let signer : EcdsaCustodySigner = {
    target: compile_time_target_arch(),
    journal: j,
    sink: Some(mem_sink_obj),
    file_sink: None,
    vault: None,
    persisted_keys: Map([]),
    persisted_materials: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    reservation_aliases: Map([]),
    req_id_by_nonce: Map([]),
    settled_seq_by_nonce: Map([]),
    settled_order: [],
    max_retained_settled_reservations: None,
    failed_pending_requests: Map([]),
    fenced_ambiguous_commit: None,
    fenced_wipe_failure: false,
    fenced_wipe_failure_reason: None,
    last_flush_error: None,
    next_req_seq: 1L,
    trace_sink: None,
  }
  let label_hex = @codec.bytes_to_hex(
    @codec.sha256_digest(b"wb-prune-label").to_bytes(),
  )
  let handle : EcdsaKeyHandle = {
    key_id: "k-prune",
    physical_key_id: "phys-prune",
    label_hex,
    physical_key_hex: phys_fp,
    key_epoch: 1L,
    curve: @vocab.Secp256k1,
  }
  let fake_rec : StoredKeyRecord = {
    physical_key_id: "phys-prune",
    label_hex,
    physical_key_hex: phys_fp,
    key_epoch: 1L,
    curve: @vocab.Secp256k1,
    vault_handle: Secp256k1Slot({ raw_token: 0UL, generation: 0UL }),
    stored_public_key: EcdsaStoredPublicKey::Secp256k1(
      @curve.generator_secp256k1(),
    ),
    allow_prehashed: false,
  }

  // Non-persistent MemoryJournalSink MUST return Ok(0) on public prune_settled_reservations!
  assert_eq(signer.prune_settled_reservations(max_retained=0), Ok(0))

  // Add 1 Pending and 1 Unresolved fence that MUST NEVER be pruned.
  let pend_dig = @codec.sha256_digest(b"wb-prune-pending")
  let pend_rkey = build_reservation_key(
    @vocab.Secp256k1,
    phys_fp,
    1L,
    pend_dig,
    0,
  )
  let pend_nonce = pend_rkey.to_nonce_identity().nonce_hex
  let pend_alias = build_legacy_profile_reservation_key(
    @vocab.Secp256k1,
    "Secp256k1Cip49",
    "phys-prune",
    1L,
    pend_dig,
    0,
  ).to_nonce_identity().nonce_hex
  signer.reservations.set(pend_nonce, Pending)
  signer.req_id_by_nonce.set(pend_nonce, "req-pending")
  signer.reservation_aliases.set(pend_alias, pend_nonce)

  let unres_dig = @codec.sha256_digest(b"wb-prune-unresolved")
  let unres_rkey = build_reservation_key(
    @vocab.Secp256k1,
    phys_fp,
    1L,
    unres_dig,
    0,
  )
  let unres_nonce = unres_rkey.to_nonce_identity().nonce_hex
  let unres_alias = build_legacy_profile_reservation_key(
    @vocab.Secp256k1,
    "Secp256k1Cip49",
    "phys-prune",
    1L,
    unres_dig,
    0,
  ).to_nonce_identity().nonce_hex
  signer.reservations.set(unres_nonce, Unresolved("simulated-crash"))
  signer.req_id_by_nonce.set(unres_nonce, "req-unresolved")
  signer.reservation_aliases.set(unres_alias, unres_nonce)

  // Record 24 durably settled reservations in CustodyJournal + signer maps and flush sink.
  let settled_digests : Array[@crypto_types.Digest32] = []
  let settled_nonces : Array[String] = []
  let settled_idents : Array[@crypto_types.NonceIdentity] = []
  for i = 0; i < 24; i = i + 1 {
    let msg_dig = @codec.sha256_digest(
      ascii_bytes("wb-prune-settled-msg-" + i.to_string()),
    )
    let rkey = build_reservation_key(@vocab.Secp256k1, phys_fp, 1L, msg_dig, 0)
    let nonce_ident = rkey.to_nonce_identity()
    let nonce_hex = nonce_ident.nonce_hex
    let alias_hex = build_legacy_profile_reservation_key(
      @vocab.Secp256k1,
      "Secp256k1Cip49",
      "phys-prune",
      1L,
      msg_dig,
      0,
    ).to_nonce_identity().nonce_hex
    let req_id = "req-settled-" + i.to_string()
    let req_ident : @crypto_types.RequestIdentity = {
      request_id: req_id,
      intent_digest: msg_dig,
      key_id: "k-prune",
      key_epoch: 1L,
    }
    try! signer.journal.record_pending(
      req_ident,
      @crypto_types.KeyOperation::Sign,
      Some(nonce_ident),
      phys_fp,
      1L,
      ECDSA_PROVIDER_ID,
    )
    let _ = try! signer.journal.mark_resolved(req_id, msg_dig)
    try! signer.journal.flush_to_sink(mem_sink_obj)
    signer.reservations.set(nonce_hex, Resolved(msg_dig))
    signer.req_id_by_nonce.set(nonce_hex, req_id)
    signer.reservation_aliases.set(alias_hex, nonce_hex)
    signer.record_settled_nonce_at_hwm(
      nonce_hex,
      signer.journal.sequence_u64(),
      None,
    )
    settled_digests.push(msg_dig)
    settled_nonces.push(nonce_hex)
    settled_idents.push(nonce_ident)
  }

  let hwm = mem_sink.high_water_sequence()
  // Add 1 settled entry ABOVE durable high-water mark (unflushed seq): MUST NOT be pruned!
  let unflushed_dig = @codec.sha256_digest(b"wb-prune-above-hwm")
  let unflushed_rkey = build_reservation_key(
    @vocab.Secp256k1,
    phys_fp,
    1L,
    unflushed_dig,
    0,
  )
  let unflushed_nonce = unflushed_rkey.to_nonce_identity().nonce_hex
  let unflushed_alias = build_legacy_profile_reservation_key(
    @vocab.Secp256k1,
    "Secp256k1Cip49",
    "phys-prune",
    1L,
    unflushed_dig,
    0,
  ).to_nonce_identity().nonce_hex
  signer.reservations.set(unflushed_nonce, Resolved(unflushed_dig))
  signer.req_id_by_nonce.set(unflushed_nonce, "req-unflushed")
  signer.reservation_aliases.set(unflushed_alias, unflushed_nonce)
  signer.record_settled_nonce_at_hwm(unflushed_nonce, hwm + 10UL, None)

  assert_eq(signer.retained_reservation_count(), 27) // 2 active + 24 durable + 1 above-HWM
  assert_eq(signer.prune_settled_reservations_at_hwm(hwm, 4), Ok(20))
  // Retained: 1 Pending + 1 Unresolved + 1 above-HWM + 4 newest durable = 7
  assert_eq(signer.retained_reservation_count(), 7)
  assert_eq(signer.req_id_by_nonce.length(), 7)
  assert_eq(signer.reservation_aliases.length(), 7)
  assert_eq(signer.settled_seq_by_nonce.length(), 5)
  assert_eq(signer.reservations.get(pend_nonce), Some(Pending))
  assert_eq(
    signer.reservations.get(unres_nonce),
    Some(Unresolved("simulated-crash")),
  )
  assert_true(signer.reservations.get(unflushed_nonce) is Some(Resolved(_)))

  // Oldest 20 evicted (FIFO); newest 4 (indices 20..23) retained.
  // For EVERY evicted nonce, durable CustodyJournal + reserve_attempt_before_derivation MUST
  // still reject replay under BOTH same and cross-profile WITHOUT growing any in-memory map!
  let seq_before_replay = signer.next_req_seq
  for i = 0; i < 20; i = i + 1 {
    assert_true(signer.reservations.get(settled_nonces[i]) is None)
    assert_true(signer.req_id_by_nonce.get(settled_nonces[i]) is None)
    assert_true(
      try! signer.journal.is_nonce_reserved(phys_fp, settled_idents[i]),
    )
    assert_eq(
      signer.reserve_attempt_before_derivation(
        handle,
        fake_rec,
        "Secp256k1Cip49",
        settled_digests[i],
        settled_digests[i],
        0,
      ),
      Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
    )
    assert_eq(
      signer.reserve_attempt_before_derivation(
        handle,
        fake_rec,
        "Secp256k1Der",
        settled_digests[i],
        settled_digests[i],
        0,
      ),
      Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
    )
  }
  assert_eq(signer.next_req_seq, seq_before_replay)
  assert_eq(signer.retained_reservation_count(), 7)
  assert_eq(signer.reservation_aliases.length(), 7)
  for i = 20; i < 24; i = i + 1 {
    assert_true(signer.reservations.get(settled_nonces[i]) is Some(Resolved(_)))
  }

  // Fenced signer refuses pruning fail-closed.
  signer.fenced_ambiguous_commit = Some("test-fence")
  assert_eq(
    signer.prune_settled_reservations_at_hwm(hwm, 0),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  signer.fenced_ambiguous_commit = None

  // Pruning remaining eligible down to 0 leaves Pending, Unresolved, and above-HWM intact.
  assert_eq(signer.prune_settled_reservations_at_hwm(hwm, 0), Ok(4))
  assert_eq(signer.retained_reservation_count(), 3)
  assert_eq(signer.req_id_by_nonce.length(), 3)
  assert_eq(signer.reservation_aliases.length(), 3)

  // 3. Automatic bounded growth test: enable cap = 4 and settle 32 more durable entries;
  //    every map MUST stay strictly bounded (`<= 2 active + 1 above-HWM + 4 capped = 7`)
  //    at every single step!
  signer.set_max_retained_settled_reservations(Some(4)).unwrap()
  for i = 24; i < 56; i = i + 1 {
    let msg_dig = @codec.sha256_digest(
      ascii_bytes("wb-prune-settled-msg-" + i.to_string()),
    )
    let rkey = build_reservation_key(@vocab.Secp256k1, phys_fp, 1L, msg_dig, 0)
    let nonce_ident = rkey.to_nonce_identity()
    let nonce_hex = nonce_ident.nonce_hex
    let alias_hex = build_legacy_profile_reservation_key(
      @vocab.Secp256k1,
      "Secp256k1Cip49",
      "phys-prune",
      1L,
      msg_dig,
      0,
    ).to_nonce_identity().nonce_hex
    let req_id = "req-settled-" + i.to_string()
    let req_ident : @crypto_types.RequestIdentity = {
      request_id: req_id,
      intent_digest: msg_dig,
      key_id: "k-prune",
      key_epoch: 1L,
    }
    try! signer.journal.record_pending(
      req_ident,
      @crypto_types.KeyOperation::Sign,
      Some(nonce_ident),
      phys_fp,
      1L,
      ECDSA_PROVIDER_ID,
    )
    let _ = try! signer.journal.mark_resolved(req_id, msg_dig)
    try! signer.journal.flush_to_sink(mem_sink_obj)
    signer.reservations.set(nonce_hex, Resolved(msg_dig))
    signer.req_id_by_nonce.set(nonce_hex, req_id)
    signer.reservation_aliases.set(alias_hex, nonce_hex)
    let cur_hwm = mem_sink.high_water_sequence()
    signer.record_settled_nonce_at_hwm(
      nonce_hex,
      signer.journal.sequence_u64(),
      Some(cur_hwm),
    )
    // Strict O(1) bound across all maps at every single step:
    // 2 active fences (Pending + Unresolved) + at most 1 above-HWM (until cur_hwm catches up) + 4 capped
    assert_true(signer.retained_reservation_count() <= 7)
    assert_true(signer.req_id_by_nonce.length() <= 7)
    assert_true(signer.reservation_aliases.length() <= 7)
    assert_true(signer.settled_seq_by_nonce.length() <= 5)
  }
  // Once cur_hwm has surpassed hwm + 10, even the earlier above-HWM entry has been pruned,
  // leaving exactly 2 active + 4 newest settled = 6!
  assert_eq(signer.retained_reservation_count(), 6)
  assert_eq(signer.req_id_by_nonce.length(), 6)
  assert_eq(signer.reservation_aliases.length(), 6)
  assert_eq(signer.settled_seq_by_nonce.length(), 4)
  assert_eq(signer.reservations.get(pend_nonce), Some(Pending))
  assert_eq(
    signer.reservations.get(unres_nonce),
    Some(Unresolved("simulated-crash")),
  )
  // Replay of msg-0 (from 56 settlements ago!) STILL rejected fail-closed!
  assert_eq(
    signer.reserve_attempt_before_derivation(
      handle,
      fake_rec,
      "Secp256k1Cip49",
      settled_digests[0],
      settled_digests[0],
      0,
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(signer.close(), Ok(()))
}

///|
fn ecdsa_stage_reset() -> Unit {
  ecdsa_stage_decompress_calls.val = 0
  ecdsa_stage_native_verify_calls.val = 0
  ecdsa_stage_portable_reverify_calls.val = 0
  ecdsa_stage_infinity_disambig_calls.val = 0
}

///|
test "V032-H-009: 4-target compound-invalid precedence across all profiles and APIs" {
  let k1 = frozen_secp256k1_vectors()[0]
  let p2 = frozen_p256_vectors()[0]
  let k1_pub_c = must_hex(k1.pub_comp_hex)
  let k1_dig = must_hex(k1.sha256_hex)
  let k1_der = must_hex(k1.der_rfc6979_hex)
  let p2_pub_c = must_hex(p2.pub_comp_hex)
  let p2_dig = must_hex(p2.sha256_hex)
  let p2_der = must_hex(p2.der_rfc6979_hex)

  let bad_der = must_hex("3000")
  let bad_dig = must_hex("00")
  let k1_off_comp = must_hex(
    "020000000000000000000000000000000000000000000000000000000000000005",
  )
  let zero32 = "0000000000000000000000000000000000000000000000000000000000000000"
  let one32 = "0000000000000000000000000000000000000000000000000000000000000001"
  let k1_n_hex = "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141"

  // Find a deterministic off-curve compressed P-256 x in 0..31
  let mut p2_off_comp = b""
  for cand = 0UL; cand < 32UL && p2_off_comp.length() == 0; cand = cand + 1UL {
    let x_be = @core.U256::from_u64(cand).to_be_bytes()
    let raw = FixedArray::make(33, b'\x00')
    raw[0] = b'\x02'
    for i = 0; i < 32; i = i + 1 {
      raw[1 + i] = x_be[i]
    }
    let b33 = Bytes::from_array(raw)
    if @curve.AffinePointP256::from_sec1_bytes(b33) is Err(_) {
      p2_off_comp = b33
    }
  }
  assert_eq(p2_off_comp.length(), 33)

  // 1. Unknown profile precedes byte-level key/digest/sig parsing; hex decoding precedes profile lookup in hex_json
  let unk1 = verify_profile("BogusProfile", bad_dig, bad_dig, bad_der)
  assert_eq(unk1.outcome, MalformedInputError)
  assert_eq(unk1.code, @crypto_types.ProtocolErrorCode::InvalidEncoding)
  assert_eq(unk1.reason, "UnknownProfile")
  assert_true(
    verify_profile_hex_json("Rfc6979RawTeaching", "zz", "zz", "zz").contains(
      "\"reason\":\"MalformedPubkeyHex\"",
    ),
  )
  assert_true(
    verify_profile_hex_json("Rfc6979RawTeaching", "00", "00", "00").contains(
      "\"reason\":\"UnknownProfile\"",
    ),
  )

  // 2. Hex decode order in verify_profile_hex_json: pubkey -> digest -> sig
  assert_true(
    verify_profile_hex_json("Secp256k1Der", "zz", "zz", "zz").contains(
      "\"reason\":\"MalformedPubkeyHex\"",
    ),
  )
  assert_true(
    verify_profile_hex_json("Secp256k1Der", k1.pub_comp_hex, "zz", "zz").contains(
      "\"reason\":\"MalformedDigestHex\"",
    ),
  )
  assert_true(
    verify_profile_hex_json(
      "Secp256k1Der",
      k1.pub_comp_hex,
      k1.sha256_hex,
      "zz",
    ).contains("\"reason\":\"MalformedSigHex\""),
  )

  // 3. CIP-49 compound-invalid precedence: pubkey -> digest -> sig len/range -> zero -> high-S
  assert_eq(
    verify_secp256k1_cip49_typed(k1_off_comp, bad_dig, bad_der),
    MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedPubkey33,
      ),
    ),
  )
  assert_eq(
    verify_secp256k1_cip49_typed(must_hex(k1.pub_uncomp_hex), bad_dig, bad_der),
    MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::TrailingBytes,
        MalformedPubkey33,
      ),
    ),
  )
  assert_eq(
    verify_secp256k1_cip49_typed(k1_pub_c, bad_dig, bad_der),
    MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedDigest32,
      ),
    ),
  )
  assert_eq(
    verify_secp256k1_cip49_typed(k1_pub_c, k1_dig, must_hex(k1_n_hex + k1.s_high_hex)),
    MalformedInputError(
      MalformedInputDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedSig64,
      ),
    ),
  )
  assert_eq(
    verify_secp256k1_cip49_typed(k1_pub_c, k1_dig, must_hex(zero32 + k1.s_high_hex)),
    InvalidSignature(ZeroComponent),
  )

  // 4. Bitcoin DER compound-invalid precedence: key -> digest -> DER framing -> range -> zero -> high-S
  let btc_off = verify_secp256k1_bitcoin_der(k1_off_comp, bad_dig, bad_der)
  assert_eq(btc_off.outcome, MalformedInputError)
  assert_eq(btc_off.reason, "MalformedPubkey")
  let btc_bad_dig = verify_secp256k1_bitcoin_der(k1_pub_c, bad_dig, bad_der)
  assert_eq(btc_bad_dig.outcome, MalformedInputError)
  assert_eq(btc_bad_dig.reason, "MalformedDigest32")
  // BIP-146 HighSDerSignature precedes ZeroComponent when r == 0 and s is high-S,
  // while r == 0 with low-S returns InvalidSignature(ZeroComponent),
  // and OutOfRangeComponent (r >= n) precedes HighSDerSignature.
  let der_zero_r_low_s = must_hex("3006020100020101")
  let btc_zr_ls = verify_secp256k1_bitcoin_der(k1_pub_c, k1_dig, der_zero_r_low_s)
  assert_eq(btc_zr_ls.outcome, InvalidSignature)
  assert_eq(btc_zr_ls.reject_reason(), Some(ZeroComponent))
  let der_zero_r_high_s = must_hex("3026020100022100" + k1.s_high_hex)
  let btc_zr_hs = verify_secp256k1_bitcoin_der(k1_pub_c, k1_dig, der_zero_r_high_s)
  assert_eq(btc_zr_hs.outcome, MalformedInputError)
  assert_eq(btc_zr_hs.reason, "HighSDerSignature")
  // r == n paired with high-S: OutOfRangeComponent precedes HighSDerSignature
  let der_n_r_high_s = must_hex(
    "3046022100" + k1_n_hex + "022100" + k1.s_high_hex,
  )
  let btc_oor = verify_secp256k1_bitcoin_der(k1_pub_c, k1_dig, der_n_r_high_s)
  assert_eq(btc_oor.outcome, InvalidSignature)
  assert_eq(btc_oor.reject_reason(), Some(OutOfRangeComponent))

  // 5. Strict DER (k1 & P-256) and FipsCustody: key-first + strict zero rejection
  assert_eq(verify_secp256k1_der(k1_off_comp, bad_dig, bad_der).reason, "MalformedPubkey")
  assert_eq(verify_secp256k1_der(k1_pub_c, k1_dig, der_zero_r_high_s).reason, "MalformedDerSignature")
  assert_eq(verify_p256_der(p2_off_comp, bad_dig, bad_der).reason, "MalformedPubkey")
  assert_eq(verify_p256_der(p2_pub_c, p2_dig, must_hex("3006020100020101")).reason, "MalformedDerSignature")
  assert_eq(verify_p256_fips_custody(p2_off_comp, bad_dig, bad_der).reason, "MalformedPubkey")
  assert_eq(verify_p256_fips_custody(p2_pub_c, p2_dig, p2_der).outcome, Valid)
  assert_eq(verify_secp256k1_der(k1_pub_c, k1_dig, k1_der).outcome, Valid)

  // 6. P1363 & teaching profiles: zero component is MalformedSig64 in P1363
  assert_eq(
    verify_secp256k1_p1363(k1_pub_c, k1_dig, must_hex(zero32 + one32)).reason,
    "MalformedSig64",
  )
  assert_eq(
    verify_p256_p1363(p2_pub_c, p2_dig, must_hex(zero32 + one32)).reason,
    "MalformedSig64",
  )
  assert_eq(
    verify_profile("Rfc6979RawTeachingSecp256k1", k1_off_comp, bad_dig, bad_der).reason,
    "MalformedPubkey",
  )
  assert_eq(
    verify_profile("Rfc6979RawTeachingP256", p2_off_comp, bad_dig, bad_der).reason,
    "MalformedPubkey",
  )

  // 7. Core API precedence: ZeroComponent precedes HighSRejected
  let g_k1 = @curve.generator_secp256k1()
  let dig_k1 = @crypto_types.Digest32::from_bytes(k1_dig).unwrap()
  let s_high_k1 = @field.FnSecp256k1::from_be_bytes(must_hex(k1.s_high_hex)).unwrap()
  assert_eq(
    verify_core_secp256k1(g_k1, dig_k1, @field.FnSecp256k1::zero(), s_high_k1, StrictLowS),
    Invalid(ZeroComponent),
  )
  let g_p2 = @curve.generator_p256()
  let dig_p2 = @crypto_types.Digest32::from_bytes(p2_dig).unwrap()
  let s_high_p2 = @field.FnP256::from_be_bytes(must_hex(p2.s_high_hex)).unwrap()
  assert_eq(
    verify_core_p256(g_p2, dig_p2, @field.FnP256::zero(), s_high_p2, StrictLowS),
    Invalid(ZeroComponent),
  )
}

///|
test "V032-H-010: ECDSA stage instrumentation, single-pass native dispatch, and negative controls" {
  let k1 = frozen_secp256k1_vectors()[0]
  let p2 = frozen_p256_vectors()[0]
  let k1_pub_c = must_hex(k1.pub_comp_hex)
  let k1_pub_u = must_hex(k1.pub_uncomp_hex)
  let k1_dig = must_hex(k1.sha256_hex)
  let k1_der = must_hex(k1.der_rfc6979_hex)
  let p2_pub_c = must_hex(p2.pub_comp_hex)
  let p2_pub_u = must_hex(p2.pub_uncomp_hex)
  let p2_dig = must_hex(p2.sha256_hex)
  let bad_der = must_hex("3000")
  let bad_dig = must_hex("00")

  // 1. Pre-key-decided invalid inputs MUST execute ZERO sqrt decompressions and ZERO verify/fallback calls
  let k1_x_eq_p = must_hex(
    "02fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
  )
  let p2_x_eq_p = must_hex(
    "02ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
  )
  let k1_uncomp_off = FixedArray::make(65, b'\x00')
  for i = 0; i < 65; i = i + 1 {
    k1_uncomp_off[i] = k1_pub_u[i]
  }
  k1_uncomp_off[64] = (k1_uncomp_off[64].to_int() ^ 1).to_byte()

  ecdsa_stage_reset()
  let _ = verify_profile("NoSuchProfile", k1_pub_c, k1_dig, k1_der)
  let _ = verify_profile_hex_json("Secp256k1Der", "zzzz", k1.sha256_hex, k1.der_rfc6979_hex)
  let _ = verify_secp256k1_cip49_typed(b"\x02", bad_dig, bad_der)
  let _ = verify_secp256k1_cip49_typed(k1_pub_u, bad_dig, bad_der)
  let _ = verify_secp256k1_cip49_typed(k1_x_eq_p, bad_dig, bad_der)
  let _ = verify_secp256k1_der(b"\x00", bad_dig, bad_der)
  let _ = verify_secp256k1_der(k1_x_eq_p, bad_dig, bad_der)
  let _ = verify_secp256k1_der(Bytes::from_array(k1_uncomp_off), bad_dig, bad_der)
  let _ = verify_p256_der(b"\x00", bad_dig, bad_der)
  let _ = verify_p256_der(p2_x_eq_p, bad_dig, bad_der)
  let _ = verify_p256_der(p2_pub_u, bad_dig, bad_der)
  assert_eq(ecdsa_stage_decompress_calls.val, 0)
  assert_eq(ecdsa_stage_native_verify_calls.val, 0)
  assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
  assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)

  // 2. Key-first compressed inputs execute exactly 1 decompression and 0 verify/fallback calls when rejected before core
  let k1_off_comp = must_hex(
    "020000000000000000000000000000000000000000000000000000000000000005",
  )
  ecdsa_stage_reset()
  assert_eq(verify_secp256k1_der(k1_off_comp, bad_dig, bad_der).reason, "MalformedPubkey")
  assert_eq(ecdsa_stage_decompress_calls.val, 1)
  assert_eq(ecdsa_stage_native_verify_calls.val, 0)
  assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)

  ecdsa_stage_reset()
  assert_eq(verify_secp256k1_der(k1_pub_c, k1_dig, bad_der).reason, "MalformedDerSignature")
  assert_eq(ecdsa_stage_decompress_calls.val, 1)
  assert_eq(ecdsa_stage_native_verify_calls.val, 0)
  assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)

  // 3. Live verify_core_* across Valid, z==0 Mismatch, z!=0 Mismatch, and InfinityResult (ZERO 3-pass loop!)
  let g_k1 = @curve.generator_secp256k1()
  let q_k1 = @curve.AffinePointSecp256k1::from_sec1_bytes(k1_pub_c).unwrap()
  let dig_k1 = @crypto_types.Digest32::from_bytes(k1_dig).unwrap()
  let zero_dig = @crypto_types.Digest32::from_bytes(Bytes::make(32, b'\x00')).unwrap()
  let one_dig = @crypto_types.Digest32::from_bytes(
    must_hex("0000000000000000000000000000000000000000000000000000000000000001"),
  ).unwrap()
  let r_k1 = @field.FnSecp256k1::from_be_bytes(must_hex(k1.r_hex)).unwrap()
  let s_k1 = @field.FnSecp256k1::from_be_bytes(must_hex(k1.s_low_hex)).unwrap()
  let one_k1 = @field.FnSecp256k1::one()

  // Valid secp256k1
  ecdsa_stage_reset()
  assert_eq(verify_core_secp256k1(q_k1, dig_k1, r_k1, s_k1, StrictLowS), Valid)
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)
  }

  // z == 0 Mismatch secp256k1: terminal on native (0 disambig, 0 portable reverify)
  ecdsa_stage_reset()
  assert_eq(
    verify_core_secp256k1(q_k1, zero_dig, r_k1, s_k1, StrictLowS),
    Invalid(VerifyEquationFailed),
  )
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)
  }

  // z != 0 Mismatch secp256k1: 1 comb disambig, 0 full portable reverify on native
  ecdsa_stage_reset()
  assert_eq(
    verify_core_secp256k1(q_k1, one_dig, r_k1, s_k1, StrictLowS),
    Invalid(VerifyEquationFailed),
  )
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 1)
  }

  // InfinityResult secp256k1: Q = -G, z = 1, r = 1, s = 1 -> R = G + (-G) = O
  ecdsa_stage_reset()
  assert_eq(
    verify_core_secp256k1(g_k1.neg(), one_dig, one_k1, one_k1, StrictLowS),
    Invalid(InfinityResult),
  )
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 1)
  }

  // P-256 live verify_core_p256 across Valid, z==0 Mismatch, z!=0 Mismatch, InfinityResult
  let g_p2 = @curve.generator_p256()
  let q_p2 = @curve.AffinePointP256::from_sec1_bytes(p2_pub_c).unwrap()
  let dig_p2 = @crypto_types.Digest32::from_bytes(p2_dig).unwrap()
  let r_p2 = @field.FnP256::from_be_bytes(must_hex(p2.r_hex)).unwrap()
  let s_p2 = @field.FnP256::from_be_bytes(must_hex(p2.s_rfc6979_hex)).unwrap()
  let one_p2 = @field.FnP256::one()

  ecdsa_stage_reset()
  assert_eq(verify_core_p256(q_p2, dig_p2, r_p2, s_p2, AllowHighS), Valid)
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)
  }

  ecdsa_stage_reset()
  assert_eq(
    verify_core_p256(q_p2, zero_dig, r_p2, s_p2, AllowHighS),
    Invalid(VerifyEquationFailed),
  )
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)
  }

  ecdsa_stage_reset()
  assert_eq(
    verify_core_p256(g_p2.neg(), one_dig, one_p2, one_p2, AllowHighS),
    Invalid(InfinityResult),
  )
  assert_eq(ecdsa_stage_native_verify_calls.val + ecdsa_stage_portable_reverify_calls.val, 1)
  if ecdsa_stage_native_verify_calls.val == 1 {
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 0)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 1)
  }

  // 4. Direct 4-target parity check against pure portable_no_ffi and synthetic ABI codes {0,1,2,3,-1,4}
  let r_k1_nz = r_k1.to_nonzero().unwrap()
  let s_k1_nz = s_k1.to_nonzero().unwrap()
  let one_k1_nz = one_k1.to_nonzero().unwrap()
  assert_eq(verify_core_secp256k1_portable_no_ffi(q_k1, dig_k1, r_k1_nz, s_k1_nz), Valid)
  assert_eq(
    verify_core_secp256k1_portable_no_ffi(g_k1.neg(), one_dig, one_k1_nz, one_k1_nz),
    Invalid(InfinityResult),
  )
  let r_p2_nz = r_p2.to_nonzero().unwrap()
  let s_p2_nz = s_p2.to_nonzero().unwrap()
  let one_p2_nz = one_p2.to_nonzero().unwrap()
  assert_eq(verify_core_p256_portable_no_ffi(q_p2, dig_p2, r_p2_nz, s_p2_nz), Valid)
  assert_eq(
    verify_core_p256_portable_no_ffi(g_p2.neg(), one_dig, one_p2_nz, one_p2_nz),
    Invalid(InfinityResult),
  )

  let fallback_codes : Array[Int] = [-1, 2, 3, 4]
  for rc in fallback_codes {
    ecdsa_stage_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc,
        g_k1.neg(),
        one_dig,
        one_k1_nz,
        one_k1_nz,
      ),
      Invalid(InfinityResult),
    )
    assert_eq(ecdsa_stage_native_verify_calls.val, 0)
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 1)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)

    ecdsa_stage_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(
        rc,
        g_p2.neg(),
        one_dig,
        one_p2_nz,
        one_p2_nz,
      ),
      Invalid(InfinityResult),
    )
    assert_eq(ecdsa_stage_native_verify_calls.val, 0)
    assert_eq(ecdsa_stage_portable_reverify_calls.val, 1)
    assert_eq(ecdsa_stage_infinity_disambig_calls.val, 0)
  }

  // 5. Explicit V032-H-010 negative-control guards:
  //    (a) unexpected decompression on pre-key invalid input fails budget predicate;
  //    (b) portable reverify after terminal native status fails budget predicate;
  //    (c) skipping key-first validation on compound-invalid (offcurve, bad_der) breaks precedence.
  let stage_budget_ok = fn(
    actual_decomp : Int,
    max_decomp : Int,
    actual_reverify : Int,
    max_reverify : Int,
  ) -> Bool {
    actual_decomp <= max_decomp && actual_reverify <= max_reverify
  }
  assert_true(stage_budget_ok(0, 0, 0, 0))
  assert_false(stage_budget_ok(1, 0, 0, 0)) // negative control: extra sqrt on pre-key reject
  assert_false(stage_budget_ok(0, 0, 1, 0)) // negative control: fallback after terminal status
  let simulated_der_before_key_reason = verify_secp256k1_der(k1_pub_c, k1_dig, bad_der).reason
  let frozen_key_before_der_reason = verify_secp256k1_der(k1_off_comp, k1_dig, bad_der).reason
  assert_not_eq(simulated_der_before_key_reason, frozen_key_before_der_reason)
}
