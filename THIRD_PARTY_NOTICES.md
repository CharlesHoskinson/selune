# Third-Party Notices and Attribution

This project is licensed under the canonical **Apache License, Version 2.0** (see [`LICENSE`](LICENSE), verbatim `https://www.apache.org/licenses/LICENSE-2.0.txt`, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).

Copyright (c) 2026 Charles Hoskinson and contributors.

This file inventories third-party artifacts redistributed in this repository, build-time fetched vendor repositories, upstream study references, and external host tools pinned in [`toolchain.lock`](toolchain.lock).

---

## 1. Redistributed Third-Party Files in This Repository

| Path | Upstream Project | Version / Revision | License | Upstream URL |
|---|---|---|---|---|
| `schemas/vendor/ogs-1.1.0.schema.json` | Neo4j Ontology Graph Specification (`neo4j/ontology-graph-spec`) | `1.1.0` | Apache-2.0 | `https://github.com/neo4j/ontology-graph-spec` |
| `mars-site/vendor/three.module.min.js` & `site/mars-3d/vendor/three.module.min.js` | Three.js (`mrdoob/three.js`, Copyright 2010–2024 Three.js Authors) | `r170` | MIT | `https://github.com/mrdoob/three.js` |
| `mars-site/vendor/fonts/{cinzel,inter,jetbrains-mono}-*.woff2` (and `site/mars-3d/vendor/fonts/`) | Cinzel, Inter, and JetBrains Mono webfonts (license texts bundled alongside fonts) | Self-hosted subsets | SIL OFL-1.1 | `https://fonts.google.com` · `https://rsms.me/inter/` · `https://www.jetbrains.com/lp/mono/` |
| `examples/oracles/ecdsa/wycheproof/ecdsa_secp256*.json` (with `LICENSE`) | Project Wycheproof (`C2SP/wycheproof`) ECDSA `secp256k1` and `secp256r1` v1 test vectors | `c0cfeee0654850a5f407628a00381e6e685227cd` | Apache-2.0 | `https://github.com/C2SP/wycheproof` |
| `examples/oracles/cardano-ledger/conway/` (with `LICENSE`, `NOTICE`, `MANIFEST.sha256`) | Cardano Ledger (`IntersectMBO/cardano-ledger`) Conway STS reference rules and Imp test specifications | `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0` | Apache-2.0 | `https://github.com/IntersectMBO/cardano-ledger` |
| `libs/crypto_curve/bls12381/corpus_vectors_wbtest.mbt` (test cases copied into a MoonBit test file) | Plutus (`IntersectMBO/plutus`) UPLC conformance corpus, `plutus-conformance/test-cases/uplc` | `0485f672f6de12df4132d87779671a37a87bc1b2` | Apache-2.0 | `https://github.com/IntersectMBO/plutus` |
| `libs/cardano_cek/cek_upstream_corpus_test.mbt` (test cases copied into a MoonBit test file) | Plutus (`IntersectMBO/plutus`) UPLC conformance corpus, `plutus-conformance/test-cases/uplc` | `0485f672f6de12df4132d87779671a37a87bc1b2` | Apache-2.0 | `https://github.com/IntersectMBO/plutus` |

All other third-party source trees and scraped documentation corpora (including Effect v3/v4 and Quint/Veil upstream documentation and source files) have been omitted from this distribution; only first-party technical synthesis notes with upstream links are included under `docs/`.

---

## 2. Build-Time Fetched Vendor Repositories (Not Redistributed)

The directories under `tools/vendor/` are excluded via `.gitignore` and reproduced locally from pinned commits in [`toolchain.lock`](toolchain.lock) using `scripts/fetch-vendor.sh` (verified with `scripts/fetch-vendor.sh --verify-only`):

| Vendor Path | Upstream Repository | Pinned Commit (`toolchain.lock`) | License | Upstream URL |
|---|---|---|---|---|
| `tools/vendor/tree-sitter-moonbit` | `moonbitlang/tree-sitter-moonbit` | `dd8c9ebab659cf5cd039342704e42aca88b2b34a` | Apache-2.0 | `https://github.com/moonbitlang/tree-sitter-moonbit` |
| `tools/vendor/parser` | `moonbitlang/parser` | `d7972eacc35bf9fa6eeaa0d0135096b17227270a` | Apache-2.0 | `https://github.com/moonbitlang/parser` |
| `tools/vendor/moonbit-agent-guide` | `moonbitlang/moonbit-agent-guide` | `7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442` | No root license file; `moonbit-refactoring/LICENSE` is MIT (Copyright (c) 2026 bobzhang) | `https://github.com/moonbitlang/moonbit-agent-guide` |

---

## 3. Upstream Sources Referenced in First-Party Study Documents

Our first-party engineering studies under `docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md` and `docs/quint-veil-study/QUINT-VEIL-LEAN-GUIDE.md` analyze the following upstream projects without redistributing their source or documentation files:

| Project | Revision / Version Reviewed | License | Upstream URL |
|---|---|---|---|
| Effect (`Effect-TS/effect` & `effect.website`) | `v4.1.7` (and v3/v4 docs) | MIT | `https://github.com/Effect-TS/effect` · `https://effect.website` |
| Quint (`informalsystems/quint`) | `v0.35.0` | Apache-2.0 | `https://github.com/informalsystems/quint` · `https://quint-lang.org` |
| Veil (`verse-lab/veil`) | `2.0` (`57447722e7f25f06c75cff8735d10d41697afc14`) | Apache-2.0 | `https://github.com/verse-lab/veil` · `https://veil.dev` |
| MoonBit Standard Library (`moonbitlang/core`) | `1.0.0-rc3+59b6157b9` | Apache-2.0 | `https://github.com/moonbitlang/core` |

---

## 4. External Runtime, Build, and Verification Tools (Pinned in `toolchain.lock`)

The following external tools and libraries are installed in the host environment and pinned in [`toolchain.lock`](toolchain.lock), not redistributed in this repository:

| Component | Pinned Version | License | Upstream URL |
|---|---|---|---|
| MoonBit Toolchain (`moon`, `moonc`, `moonrun`, `core`) | `1.0.0-rc3+59b6157b9` / `0.1.20261218` | Apache-2.0 / MoonBit Toolchain License (see `~/.moon/CREDITS.md`) | `https://www.moonbitlang.com` · `https://github.com/moonbitlang/core` |
| `moonbitlang/x` (Mooncakes registry package) | `0.5.10` (`sha256:c587149c...6550ac`) | Apache-2.0 | `https://github.com/moonbitlang/x` |
| Why3 (bundled in MoonBit toolchain) | `1.7.2` | LGPL-2.1-only | `https://www.why3.org` |
| Z3 Theorem Prover | `5.3.3` | MIT | `https://github.com/Z3Prover/z3` |
| cvc5 SMT Solver | `1.4.2` | BSD-3-Clause | `https://github.com/cvc5/cvc5` |
| Lean 4 | `4.35.0` (`eb6cafb7290e8bd5f2937522d8d804f58f02bafc`) | Apache-2.0 | `https://github.com/leanprover/lean4` |
| Quint CLI | `0.35.0` | Apache-2.0 | `https://github.com/informalsystems/quint` |
| Veil 2.0 Lean Workspace | `57447722e7f25f06c75cff8735d10d41697afc14` | Apache-2.0 | `https://github.com/verse-lab/veil` |
| Tree-sitter CLI | `0.26.9` | MIT | `https://github.com/tree-sitter/tree-sitter` |
| Graphify (`graphifyy`, optional layer) | `0.9.121` | Apache-2.0 (see package `LICENSE`, `LICENSE-MIT`, `NOTICE`) | `https://github.com/Graphify-Labs/graphify` |
| SQLite | `3.54.0` | Public Domain | `https://www.sqlite.org` |
| Bubblewrap (`bwrap`) | `0.13.1` | LGPL-2.0-or-later | `https://github.com/containers/bubblewrap` |
| Clang / LLVM | `23.1.3` | Apache-2.0 WITH LLVM-exception | `https://llvm.org` |
| Node.js | `26.13.1` | MIT | `https://nodejs.org` |
| Python | `3.14.8` | PSF-2.0 | `https://www.python.org` |
