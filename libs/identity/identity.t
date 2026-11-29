Cram CLI tests for `hoskinson/agentic_identity/cli` (`toolchain-digest` and `interface-digest`).

Deterministic `ToolchainDigest` over a pinned toolchain lock fixture:

  $ printf '[moonbit]\narch = "linux-aarch64"\ntoolchain = "1.0.0-rc1+3c0520448"\n' > sample.lock
  $ cli.exe toolchain-digest sample.lock
  tc:sha256:cfd64a9f41dd4714325be1f90a11697888e858257fd5a9a7693081f5196dc0e3

Deterministic `InterfaceDigest` with parameter alpha-equivalence:

  $ cli.exe interface-digest "pub fn verify(x : String) -> Bool"
  if:sha256:c829c850e9ebb27809900ebf574219e375739420b0415d5aa670d36e2a42e59b

  $ cli.exe interface-digest "pub fn verify(y : String) -> Bool"
  if:sha256:c829c850e9ebb27809900ebf574219e375739420b0415d5aa670d36e2a42e59b

`InterfaceDigest` changes when package trait coherence impls are included:

  $ cli.exe interface-digest "pub fn verify(x : String) -> Bool" --coherence "impl Show for Token"
  if:sha256:1902e273c4311dc732d966557974894ecc7c0c8d8cdb5aa8d338aa3fa0a68e04
