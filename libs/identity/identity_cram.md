# Identity CLI Cram Tests (`moon testcli` / `mooncram`)

Cram CLI transcript tests for `hoskinson/agentic_identity/cli` (`interface-digest`),
exercising parameter alpha-equivalence and trait coherence sensitivity natively via
MoonBit 1.0 RC1's portable `moon testcli` runner (`moon testcli test --target native identity_cram.md`).

```mooncram hoskinson/agentic_identity
$ moonx hoskinson/agentic_identity/cli interface-digest "pub fn verify(x : String) -> Bool"
if:sha256:c829c850e9ebb27809900ebf574219e375739420b0415d5aa670d36e2a42e59b

$ moonx hoskinson/agentic_identity/cli interface-digest "pub fn verify(y : String) -> Bool"
if:sha256:c829c850e9ebb27809900ebf574219e375739420b0415d5aa670d36e2a42e59b

$ moonx hoskinson/agentic_identity/cli interface-digest "pub fn verify(x : String) -> Bool" --coherence "impl Show for Token"
if:sha256:1902e273c4311dc732d966557974894ecc7c0c8d8cdb5aa8d338aa3fa0a68e04
```
