# Primary Source: GitHub `bitwuzla/bitwuzla`

- **URL:** https://github.com/bitwuzla/bitwuzla
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"Bitwuzla is a Satisfiability Modulo Theories (SMT) solver for the theories of fixed-size bit-vectors, floating-point arithmetic, arrays and uninterpreted functions and their combinations. Its name is derived from an Austrian dialect expression that can be translated as “someone who tinkers with bits”.","full_name":"bitwuzla/bitwuzla","html_url":"https://github.com/bitwuzla/bitwuzla","language":"SMT","license":"NOASSERTION","pushed_at":"2026-11-30T23:14:53Z","stargazers_count":420,"topics":[]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[{"assets":[{"name":"Bitwuzla-Linux-arm64-static-latest.zip","size":5205689},{"name":"Bitwuzla-Linux-x86_64-static-latest.zip","size":5681845},{"name":"Bitwuzla-macOS-arm64-static-latest.zip","size":6735869},{"name":"Bitwuzla-Win64-x86_64-static-latest.zip","size":5562164}],"name":"latest","prerelease":true,"published_at":"2025-06-19T23:27:49Z","tag_name":"latest"},{"assets":[{"name":"Bitwuzla-Linux-arm64-static.zip","size":5204309},{"name":"Bitwuzla-Linux-x86_64-static.zip","size":5682283},{"name":"Bitwuzla-macOS-arm64-static.zip","size":6734451},{"name":"Bitwuzla-Win64-x86_64-static.zip","size":5560972}],"name":"Release 0.11.0","prerelease":false,"published_at":"2026-11-21T02:11:32Z","tag_name":"0.11.0"},{"assets":[{"name":"Bitwuzla-Linux-arm64-static.zip","size":5159313},{"name":"Bitwuzla-Linux-x86_64-static.zip","size":5635600},{"name":"Bitwuzla-macOS-arm64-static.zip","size":6683509},{"name":"Bitwuzla-Win64-x86_64-static.zip","size":5508443}],"name":"Release 0.10.0","prerelease":false,"published_at":"2026-11-13T23:11:39Z","tag_name":"0.10.0"}]
```

## Latest Tags
```json
[{"name":"smtcomp-2021","sha":"58bb2570606e7d9c8cecd36b93ec96f0128b8f54"},{"name":"latest","sha":"6971bfdc0f174bb8cd8d17b1cf6c3af80d912f2c"},{"name":"0.11.0","sha":"381547632149ad52998f8ef202823d67fa694895"},{"name":"0.10.0","sha":"d25226df00650ae2006769c03ba9533b1a658698"},{"name":"0.9.1","sha":"8d1eb01093ae54d9b4586456b69c3bf31000a4c2"}]
```

## Upstream README Excerpt (first 180 lines)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
![CI](https://github.com/bitwuzla/bitwuzla/actions/workflows/ci.yml/badge.svg?branch=main)

# Bitwuzla

Bitwuzla is a Satisfiability Modulo Theories (SMT) solver for the theories
of fixed-size bit-vectors, floating-point arithmetic, arrays, uninterpreted
functions and their combinations.

If you are using Bitwuzla in your work, or if you incorporate it into software
of your own, we invite you to send us a description and link to your
project/software, so that we can link it as third party
application on [bitwuzla.github.io](https://bitwuzla.github.io).

## Website

More information about Bitwuzla is available at: https://bitwuzla.github.io

## Documentation

Documentation for Bitwuzla is available at: https://bitwuzla.github.io/docs

## Download

The latest version of Bitwuzla is available on GitHub:
https://github.com/bitwuzla/bitwuzla

## Build and Installation Instructions

Bitwuzla can be built on Linux, macOS. For Windows, it can be built using
MSYS2 or cross-compiled via Mingw-w64.

For detailed build and installation instructions
see [docs/install.rst](docs/install.rst).

## Citing Bitwuzla

A [comprehensive system description](https://bitwuzla.github.io/data/NiemetzP-CAV23.pdf)
of Bitwuzla was presented and published at CAV 2023.
Please use the following Bibtex for citing Bitwuzla.

```
@inproceedings{DBLP:conf/cav/NiemetzP23,
  author       = {Aina Niemetz and
                  Mathias Preiner},
  editor       = {Constantin Enea and
                  Akash Lal},
  title        = {Bitwuzla},
  booktitle    = {Computer Aided Verification - 35th International Conference, {CAV}
                  2023, Paris, France, July 17-22, 2023, Proceedings, Part {II}},
  series       = {Lecture Notes in Computer Science},
  volume       = {13965},
  pages        = {3--17},
  publisher    = {Springer},
  year         = {2023},
  url          = {https://doi.org/10.1007/978-3-031-37703-7\_1},
  doi          = {10.1007/978-3-031-37703-7\_1},
  timestamp    = {Fri, 21 Jul 2023 17:55:59 +0200},
  biburl       = {https://dblp.org/rec/conf/cav/NiemetzP23.bib},
  bibsource    = {dblp computer science bibliography, https://dblp.org}
}
```

## Contributing

Please refer to our [contributing guidelines](CONTRIBUTING.md).
