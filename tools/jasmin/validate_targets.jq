# Binding and compiler options shared by local generation and strict replay.
def binding:
  (.source | capture("^jazz/(?<arch>aarch64|x86_64)/(?<stem>[A-Za-z0-9_]+)[.]jazz$")) as $p |
  (if $p.arch == "aarch64" then "armv8a" else "x86-64" end) as $arch |
  (if $arch == "armv8a" then "-arch armv8a -stack-zero loop -wall"
   elif (["secp256k1_point_pub","p256_point_pub","noncrypto_bounded_checksum"] | index($p.stem)) != null
     then "-arch x86-64 -wall"
   else "-arch x86-64 -stack-zero loopSCT -wall" end) as $flags |
  .id == ($p.stem + (if $arch == "armv8a" then "_armv8a" else "_x86_64" end)) and
  .target_arch == $arch and .generated_asm == ("gen/" + $p.arch + "/" + $p.stem + ".s") and
  .flags == $flags and .compile_cmd == ("jasminc " + $flags + " -o " + .generated_asm + " " + .source);
.artifacts | length > 0 and all([binding] == [true])
