# Primary Source: GitHub `model-checking/kani`

- **URL:** https://github.com/model-checking/kani
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"A model checker for Rust programs.","full_name":"model-checking/kani","html_url":"https://github.com/model-checking/kani","language":"Rust","license":"Apache-2.0","pushed_at":"2026-11-30T05:42:02Z","stargazers_count":3803,"topics":["model-checking","rust","verification"]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[{"assets":[{"name":"kani-0.68.0-aarch64-apple-darwin.tar.gz","size":109324486},{"name":"kani-0.68.0-aarch64-unknown-linux-gnu.tar.gz","size":138862660},{"name":"kani-0.68.0-x86_64-apple-darwin.tar.gz","size":111101506},{"name":"kani-0.68.0-x86_64-unknown-linux-gnu.tar.gz","size":140315343}],"name":"kani-0.68.0","prerelease":false,"published_at":"2026-09-16T03:43:14Z","tag_name":"kani-0.68.0"},{"assets":[{"name":"kani-0.67.0-aarch64-apple-darwin.tar.gz","size":104168339},{"name":"kani-0.67.0-aarch64-unknown-linux-gnu.tar.gz","size":137826806},{"name":"kani-0.67.0-x86_64-apple-darwin.tar.gz","size":109597412},{"name":"kani-0.67.0-x86_64-unknown-linux-gnu.tar.gz","size":143387767}],"name":"kani-0.67.0","prerelease":false,"published_at":"2026-01-16T17:06:21Z","tag_name":"kani-0.67.0"},{"assets":[{"name":"kani-0.66.0-aarch64-apple-darwin.tar.gz","size":105867717},{"name":"kani-0.66.0-aarch64-unknown-linux-gnu.tar.gz","size":139998717},{"name":"kani-0.66.0-x86_64-apple-darwin.tar.gz","size":111362640},{"name":"kani-0.66.0-x86_64-unknown-linux-gnu.tar.gz","size":145366499}],"name":"kani-0.66.0","prerelease":false,"published_at":"2025-11-06T09:40:03Z","tag_name":"kani-0.66.0"}]
```

## Latest Tags
```json
[{"name":"kani-0.68.0","sha":"0d2328a93f0e0ff66132d6bfa1a7d884877cf862"},{"name":"kani-0.67.0","sha":"4feaaad1d6a2378a6ff6caa3b4fc5d6999c7bb5d"},{"name":"kani-0.66.0","sha":"b37b90f4081da4e4194b1c8a728c117128d5e06e"},{"name":"kani-0.65.0","sha":"677c791e8a3e6b59da3616f4323d8f3ce989bc51"},{"name":"kani-0.64.0","sha":"96f7e59a8c8058f3edbdcc4d52940e376d54ff09"}]
```

## Upstream README Excerpt (first 180 lines)

![](./kani-logo.png)
[![Kani regression](https://github.com/model-checking/kani/actions/workflows/kani.yml/badge.svg)](https://github.com/model-checking/kani/actions/workflows/kani.yml)
[![Nightly: CBMC Latest](https://github.com/model-checking/kani/actions/workflows/cbmc-latest.yml/badge.svg)](https://github.com/model-checking/kani/actions/workflows/cbmc-latest.yml)

The Kani Rust Verifier is a bit-precise model checker for Rust.

Kani is useful for checking both safety and correctness of Rust code.
- *Safety*: Kani automatically checks for many kinds of [undefined behavior](https://model-checking.github.io/kani/undefined-behaviour.html).
This makes it particularly useful for verifying unsafe code blocks in Rust, where the "[unsafe superpowers](https://doc.rust-lang.org/stable/book/ch19-01-unsafe-rust.html#unsafe-superpowers)" are unchecked by the compiler.
- *Correctness*: Kani automatically checks panics (e.g. `unwrap()` on `None`), arithmetic overflows, and custom correctness properties, either in the form of assertions (`assert!(...)`) or [function contracts](https://model-checking.github.io/kani/reference/experimental/contracts.html).

## Installation

To install the latest version of Kani ([Rust 1.58+; Linux or Mac](https://model-checking.github.io/kani/install-guide.html)), run:

```bash
cargo install --locked kani-verifier
cargo kani setup
```

See [the installation guide](https://model-checking.github.io/kani/install-guide.html) for more details.

## How to use Kani

Similar to testing, you write a harness, but with Kani you can check all possible values using `kani::any()`:

```rust
use my_crate::{function_under_test, meets_specification};

#[kani::proof]
fn check_my_property() {
   // Create a nondeterministic input
   let input: u8 = kani::any();

   // Call the function under verification
   let output = function_under_test(input);

   // Check that it meets the specification
   assert!(meets_specification(input, output));
}
```

Kani will try to prove that all valid inputs produce outputs that satisfy the specification, without panicking or exhibiting unexpected behavior.
This example is simple; we highly recommend following [the tutorial](https://model-checking.github.io/kani/kani-tutorial.html) to learn more about how to use Kani.

## GitHub Action

Use Kani in your CI with `model-checking/kani-github-action@VERSION`. See the
[GitHub Action section in the Kani
book](https://model-checking.github.io/kani/install-github-ci.html)
for details.

## Citing Kani

If you use Kani in your research, please cite our ASE 2026 paper.

ACM Reference Format:

> Rémi Delmas, Zyad Hassan, Qinheping Hu, Rahul Kumar, Felipe R. Monteiro, Thanh Nguyen, Adrián Palacios, Celina Val, Michael Tautschnig, Justus Adam, Daniel Schwartz-Narbonne, and Carolyn Zech. 2026. Kani: A Model Checker for Rust. In *Proceedings of the 41st IEEE/ACM International Conference on Automated Software Engineering (ASE '26), October 12–16, 2026, Munich, Germany*. ACM, New York, NY, USA, 13 pages. <https://doi.org/10.1145/3832783.3834499>

BibTeX:

```bibtex
@inproceedings{kani-ase-2026,
  author    = {Delmas, R{\'e}mi and Hassan, Zyad and Hu, Qinheping and Kumar, Rahul and
               Monteiro, Felipe R. and Nguyen, Thanh and Palacios, Adri{\'a}n and
               Val, Celina and Tautschnig, Michael and Adam, Justus and
               Schwartz-Narbonne, Daniel and Zech, Carolyn},
  title     = {{Kani}: A Model Checker for {Rust}},
  year      = {2026},
  publisher = {Association for Computing Machinery},
  address   = {New York, NY, USA},
  url       = {https://doi.org/10.1145/3832783.3834499},
  doi       = {10.1145/3832783.3834499},
  booktitle = {Proceedings of the 41st IEEE/ACM International Conference on Automated Software Engineering},
  numpages  = {13},
  location  = {Munich, Germany},
  series    = {ASE '26}
}
```

The same citation is available in machine-readable form in [CITATION.cff](CITATION.cff),
which powers GitHub's *Cite this repository* button.

## Security
See [SECURITY](https://github.com/model-checking/kani/security/policy) for more information.

## Contributing
If you are interested in contributing to Kani, please take a look at [the developer documentation](https://model-checking.github.io/kani/dev-documentation.html).

## License
### Kani
Kani is distributed under the terms of both the MIT license and the Apache License (Version 2.0).

See [LICENSE-APACHE](LICENSE-APACHE) and [LICENSE-MIT](LICENSE-MIT) for details.

### Rust
Kani contains code from the Rust project.
Rust is primarily distributed under the terms of both the MIT license and the Apache License (Version 2.0), with portions covered by various BSD-like licenses.

See [the Rust repository](https://github.com/rust-lang/rust) for details.
