# Primary Source: GitHub `verus-lang/verus`

- **URL:** https://github.com/verus-lang/verus
- **Retrieved via:** `gh api` (GitHub REST API)

## Repository Metadata
```json
{"default_branch":"main","description":"Verified Rust for low-level systems code","full_name":"verus-lang/verus","html_url":"https://github.com/verus-lang/verus","language":"Rust","license":"MIT","pushed_at":"2026-12-01T03:18:39Z","stargazers_count":3985,"topics":[]}
```

## Latest Releases & Binary Assets (Architecture Check)
```json
[{"assets":[{"name":"placeholder","size":12},{"name":"verus-0.2026.12.01.c564829-arm64-linux.zip","size":37188993},{"name":"verus-0.2026.12.01.c564829-arm64-macos.zip","size":31515677},{"name":"verus-0.2026.12.01.c564829-arm64-win.zip","size":26090180},{"name":"verus-0.2026.12.01.c564829-x86-linux.zip","size":38036297},{"name":"verus-0.2026.12.01.c564829-x86-macos.zip","size":42401136},{"name":"verus-0.2026.12.01.c564829-x86-win.zip","size":27785358}],"name":"Rolling Release 0.2026.12.01.c564829","prerelease":true,"published_at":"2026-12-01T03:18:40Z","tag_name":"release/rolling/0.2026.12.01.c564829"},{"assets":[{"name":"verus-0.2026.11.29.f823b28-arm64-linux.zip","size":37091659},{"name":"verus-0.2026.11.29.f823b28-arm64-macos.zip","size":31421090},{"name":"verus-0.2026.11.29.f823b28-arm64-win.zip","size":25996032},{"name":"verus-0.2026.11.29.f823b28-x86-linux.zip","size":37961082},{"name":"verus-0.2026.11.29.f823b28-x86-macos.zip","size":42315708},{"name":"verus-0.2026.11.29.f823b28-x86-win.zip","size":27693416}],"name":"Release 0.2026.11.29.f823b28","prerelease":false,"published_at":"2026-11-30T06:34:14Z","tag_name":"release/0.2026.11.29.f823b28"},{"assets":[{"name":"verus-0.2026.11.22.1ce6a59-arm64-linux.zip","size":37010567},{"name":"verus-0.2026.11.22.1ce6a59-arm64-macos.zip","size":31355595},{"name":"verus-0.2026.11.22.1ce6a59-arm64-win.zip","size":25921351},{"name":"verus-0.2026.11.22.1ce6a59-x86-linux.zip","size":37884042},{"name":"verus-0.2026.11.22.1ce6a59-x86-macos.zip","size":42243873},{"name":"verus-0.2026.11.22.1ce6a59-x86-win.zip","size":27636098}],"name":"Release 0.2026.11.22.1ce6a59","prerelease":false,"published_at":"2026-11-23T06:03:53Z","tag_name":"release/0.2026.11.22.1ce6a59"}]
```

## Latest Tags
```json
[{"name":"release/0.2026.11.29.f823b28","sha":"f823b28ad5034dfc7cd88674241558cf543682e0"},{"name":"release/0.2026.11.22.1ce6a59","sha":"1ce6a59bd72713cf486a7660097fe5ac57519617"},{"name":"release/0.2026.11.02.8bf68ee","sha":"8bf68ee741df833ea5d0fe6a2255126fdea87e47"},{"name":"release/0.2026.10.26.d17fbd0","sha":"d17fbd0c58abf0d5e86825ea64b96aba72b1b31f"},{"name":"release/0.2026.10.18.7d82994","sha":"7d829946231d6413a398f6e4160cdfe951261dad"}]
```

## Upstream README Excerpt (first 180 lines)

[![Quick Start](https://img.shields.io/badge/tutorial-quick%20start-informational)](https://verus-lang.github.io/verus/guide/getting_started.html) [![Verus docs](https://img.shields.io/badge/docs-verus-informational)](https://verus-lang.github.io/verus/guide/) [![Library Documentation](https://img.shields.io/badge/docs-vstd-informational)](https://verus-lang.github.io/verus/verusdoc/vstd/) [![project chat](https://img.shields.io/badge/zulip-join_chat-brightgreen.svg)](https://verus-lang.zulipchat.com)

# <a href="https://verus-lang.github.io/verus/verus/logo.html"><img height="60px" src="https://verus-lang.github.io/verus/verus/assets/verus-color.svg" alt="Verus" /></a> <a href="https://github.com/verus-lang/verus"><picture><source media="(prefers-color-scheme: dark)" height="60px" height="60px" srcset="https://verus-lang.github.io/verus/verus/assets/verus-text-dark.svg" /><img height="60px" height="60px" src="https://verus-lang.github.io/verus/verus/assets/verus-text-light.svg" alt="Verus" /></picture></a>

Verus is a tool for verifying the correctness of code written in Rust.
Developers write specifications of what their code should do,
and Verus statically checks that the executable Rust code will always 
satisfy the specifications for all possible executions of the code.
Rather than adding run-time checks, Verus instead relies on powerful solvers to
prove the code is correct.  Verus currently supports a subset of Rust (which we
are working to expand), and in some cases, it allows developers to go beyond
the standard Rust type system and statically check the correctness of code
that, for example, manipulates raw pointers.  

![VS Code Demo](source/docs/verus-demo.png)

## Status

Verus is under *active development*. Features may be broken and/or missing, and
the documentation is still incomplete. If you want to try Verus, please be
prepared to ask for help in the [💬 Zulip](https://verus-lang.zulipchat.com/).

The Verus community has published a number of research papers, and there are a
variety of industry and academic projects using Verus.  We maintain a <a
href="https://verus-lang.github.io/verus/publications-and-projects/">list</a>
of them, along with recent news coverage.
If you're using Verus please consider adding your project to that list (see the instructions there).

## Try Verus

To try Verus in your browser, please visit the [Verus Playground](https://play.verus-lang.org/).
For more involved development, please follow our [installation instructions](INSTALL.md).
Then you can dive into the documentation below, starting
with the [📖 Tutorial and reference](https://verus-lang.github.io/verus/guide/).
We also support an auto-formatter ([verusfmt](https://github.com/verus-lang/verusfmt)) for your
Verus code.

## Documentation
Our (work-in-progress) documentation resources include:
 * [📖 Tutorial and reference](https://verus-lang.github.io/verus/guide/)
 * [📖 API documentation for Verus's standard library](https://verus-lang.github.io/verus/verusdoc/vstd/)
 * [📖 Guide for verifying concurrent code](https://verus-lang.github.io/verus/state_machines/)
 * [Contributing to Verus](CONTRIBUTING.md)
 * [Best Practices](CONTRIBUTING.md#best-practices-for-publishing-verus-verified-code-on-cratesio) for publishing Verus-related crates on [crates.io](https://crates.io).
 * [Verus License](LICENSE)
 * [Verus Logos](https://verus-lang.github.io/verus/verus/logo.html)

## Examples of Using Verus
In addition to the documentation above, it can be helpful to see Verus used in action.  Here are some starting points.
 * [Publications and projects](https://verus-lang.github.io/verus/publications-and-projects/) using Verus.
 * [Videos, slides, and exercises](https://verus-lang.github.io/event-sites/2024-sosp/) from a day-long Verus tutorial.
 * [Standalone examples](https://github.com/secure-foundations/human-eval-verus/) showing Verus in use for small, concrete tasks.
 * [Small and medium-sized examples](examples) illustrating various Verus features
 * [Unit tests](source/rust_verify_test/tests) for Verus, containing examples of Verus syntax and features.
 * [Verus in the news](https://verus-lang.github.io/verus/publications-and-projects/#news)

## Getting in touch, reporting issues, and starting discussions

Please report issues or start discussions here on GitHub, or join us on [💬 Zulip](https://verus-lang.zulipchat.com/) for more realtime discussions and if you need help. Thank you for using and contributing to Verus!

We use GitHub discussions for feature requests and more open-ended conversations about
upcoming features, and we reserve GitHub issues for actionable issues (bugs) with
existing features. Don't worry though: if we think an issue should be a discussion (or
vice versa) we can always move it later.

We welcome contributions! If you'd like to contribute code, have a look at the tips in
[Contributing to Verus](CONTRIBUTING.md).

---

[<img src="source/docs/zulip-icon-circle.svg" alt="Zulip" style="height: 1em;"/> Zulip](https://zulip.com/) sponsors free hosting for Verus. Zulip is an open-source modern team chat app designed to keep both live and asynchronous conversations organized.

Special thanks to Johanna Polzin for her contribution to the design of the Verus Logo. The Verus logos (bitmap and vector) are by the <b>Verus Contributors</b> and licensed under the terms of <a href="https://creativecommons.org/licenses/by/4.0/?ref=chooser-v1" target="_blank" rel="license noopener noreferrer">Creative Commons Attribution 4.0 International<img style="height:22px!important;width:22px!important;margin-left:3px;vertical-align:text-bottom;" src="https://mirrors.creativecommons.org/presskit/icons/cc.svg?ref=chooser-v1" alt=""><img style="height:22px!important;width:22px!important;margin-left:3px;vertical-align:text-bottom;" src="https://mirrors.creativecommons.org/presskit/icons/by.svg?ref=chooser-v1" alt=""></a> license.
