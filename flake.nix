{
  # =============================================================================
  # Selûne — Full pinned Tier 0/1/2 toolchain as a Nix flake
  # =============================================================================
  #
  # Pairs with `.envrc` (direnv). Entering this directory activates a devshell
  # containing everything needed to run full Selûne (Tier 0 + 1 + 2):
  #
  #   Tier 0  moon / moonc / moonrun / moonx — MoonBit 1.0 RC1, pinned to the
  #           `toolchain.lock` toolchain `1.0.0-rc1+3c0520448` (official upstream
  #           tarballs from cli.moonbitlang.com, core bundled exactly like the
  #           upstream installer).
  #   Tier 1  git, node 26.13.1 (exact lock pin), sqlite3 + libsqlite3,
  #           tree-sitter, jq/make/unzip/xz; on Linux clang (libc++ flavour) +
  #           bubblewrap 0.13.1 (exact pin) — on Darwin the host Apple toolchain
  #           is used, as ./bin/selune does.
  #   Tier 2  z3 + cvc5 (SMT for `moon prove`), Lean 4.35.0 + lake (exact lock
  #           pin), Quint 0.35.0 (exact lock pin, official standalone release
  #           binary from github.com/quint-co/quint).
  #
  # MoonBit bootstrap policy: the pinned toolchain is exposed as
  # `packages.moonbit`; on first shell entry, if `~/.moon/bin/moon` is missing,
  # the shell hook seeds the standard `~/.moon` layout from the nix package
  # (bin/lib/include/share symlinks + `moon update` registry). An existing
  # user-managed `~/.moon` install always wins — delete `~/.moon` and re-enter
  # to re-provision from nix.
  #
  # One-time, network-requiring steps (not run automatically on entry):
  #   - `quint veil install` — downloads elan/Lean and builds the Veil 2.0
  #     workspace under ~/.quint/veil (required for Tier 2 `quint-veil` check).
  #   - `./scripts/fetch-vendor.sh` — vendor checkouts for tools/vendor/.
  #
  # Linux-only quirk (upstream bug, verified in an aarch64-linux container):
  #   the cvc5 lake package in quint's Veil workspace lists libcadical.a before
  #   libcvc5.a, and GNU ld does not rescan archives, so the linked
  #   libcvc5_cvc5.so keeps undefined CaDiCaL symbols and `quint veil install`
  #   fails on Smt.Reconstruct (macOS works because ld64 iterates archives to
  #   closure — the upstream Linux CI is red/cancelled for the same reason).
  #   Workaround after the failed build, then re-run `quint veil install`:
  #     cd ~/.quint/veil/workspace-*/.lake/packages/cvc5/.lake/build/lib && \
  #     sed -i 's|^"\(.*libcadical\.a\)"$|-Wl,--start-group\n"\1"|; s|^"\(.*libpicpolyxx\.a\)"$|"\1"\n-Wl,--end-group|' libcvc5_cvc5.so.rsp && \
  #     gcc -shared -o libcvc5_cvc5.so @libcvc5_cvc5.so.rsp
  #
  # Deliberate version deltas vs toolchain.lock (both pass ./bin/selune doctor,
  # including --strict-tier, which does not pin these): z3 5.4.1 (lock: 5.3.3)
  # and tree-sitter 0.27.1 (lock: 0.26.9) — taken from nixpkgs so they build
  # natively on every supported platform. Optional off-critical-path tools
  # (graphify — Python/uv, drwatt — cargo) are intentionally not installed
  # (zero-Python trust policy; they are optional WARNs in doctor).
  #
  # nixpkgs is pinned to the snapshot that ships nodejs_26 26.13.1 / lean4 4.35.0
  # / cvc5 1.4.2 exactly as pinned by toolchain.lock (flakehub nixpkgs-weekly
  # 2026-11-21 mirror of nixpkgs 2786a2a72088ecf32aea5b3ec52099e6a7cff78f).

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/2786a2a72088ecf32aea5b3ec52099e6a7cff78f";

  outputs =
    { self, nixpkgs }:
    let
      lib = nixpkgs.lib;

      # MoonBit upstream distributes binaries for exactly these host platforms
      # (see https://cli.moonbitlang.com/install/unix.sh).
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f system nixpkgs.legacyPackages.${system});

      # ----- toolchain.lock pins (kept in sync with ./toolchain.lock) -----
      moonbitToolchain = "1.0.0-rc1+3c0520448"; # [moonbit] toolchain / core / moonc
      quintVersion = "0.35.0"; # [platform] quint

      moonbitPlatform = {
        x86_64-linux = "linux-x86_64";
        aarch64-linux = "linux-aarch64";
        aarch64-darwin = "darwin-aarch64";
      };
      moonbitBinariesHash = {
        linux-x86_64 = "sha256:113527a9037fe12e463e6ac1e7698116bf703730243096328e4ac7e2774307c0";
        linux-aarch64 = "sha256:258cbac118ab59c45fc3b419b6984d2b25cdeab43dd821f3d4cb1d2f671c16d2";
        darwin-aarch64 = "sha256:c0d96efba88ba40f59c0e08fb97dd4a8a44e09c17591536817aea4873351394a";
      };
      # The core tarball is platform-independent.
      moonbitCoreHash = "sha256:a3f7d82f1195e28ad9aad7b9b8b4cbca490cbf8146b306a376ea3beba4173751";

      # ----- MoonBit 1.0 RC1 (Tier 0) -----
      # Replicates https://cli.moonbitlang.com/install/unix.sh against the
      # pinned upstream tarballs: extract the MOON_HOME layout, add the `moonx`
      # driver symlink, then bundle core for all targets. The result is a
      # complete (read-only) MOON_HOME; the devshell bootstraps the user's
      # ~/.moon from it and keeps the registry writable there.
      moonbitFor =
        system: pkgs:
        let
          platform = moonbitPlatform.${system};
          urlEncoded = lib.replaceStrings [ "+" ] [ "%2B" ] moonbitToolchain;
          moonbitBinaries = pkgs.fetchurl {
            url = "https://cli.moonbitlang.com/binaries/${urlEncoded}/moonbit-${platform}.tar.gz";
            hash = moonbitBinariesHash.${platform};
          };
          moonbitCore = pkgs.fetchurl {
            url = "https://cli.moonbitlang.com/cores/core-${urlEncoded}.tar.gz";
            hash = moonbitCoreHash;
          };
        in
        pkgs.stdenv.mkDerivation {
          pname = "moonbit";
          version = moonbitToolchain;

          # Prebuilt upstream binaries: on Linux the ELF interpreter/rpath must
          # be patched so the toolchain runs inside the build sandbox and on
          # NixOS. Verified via readelf on the pinned tarballs: the binaries
          # need only glibc (libc/libm/libpthread/libdl — handled by
          # autoPatchelf via the interpreter) and libgcc_s.so.1 (from
          # stdenv.cc.cc.lib). `dontAutoPatchelf` disables the automatic
          # fixup-phase run (too late — the bundle step below executes the
          # binaries first).
          nativeBuildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            pkgs.autoPatchelfHook
          ];
          buildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            pkgs.stdenv.cc.cc.lib
          ];
          dontAutoPatchelf = pkgs.stdenv.hostPlatform.isLinux;

          dontUnpack = true;
          dontConfigure = true;
          dontBuild = true;

          installPhase =
            ''
              runHook preInstall

              mkdir -p "$out"
              tar -xf "${moonbitBinaries}" -C "$out"
              tar -xf "${moonbitCore}" -C "$out/lib"

              # `moonx` = moon invoked as the moonbitlang/x driver (upstream installer creates this symlink)
              ln -sfn moon "$out/bin/moonx"

              # Upstream tarball stores the binaries without the exec bit; the
              # official installer chmods bin/* (incl. internal/tcc).
              find "$out/bin" -type f -exec chmod +x {} +
            ''
            + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
              autoPatchelf "$out"
            ''
            + ''
              # Bundle core exactly like the upstream installer.
              export MOON_HOME="$out"
              PATH="$out/bin:$PATH" "$out/bin/moon" -C "$out/lib/core" bundle --warn-list -a --all
              PATH="$out/bin:$PATH" "$out/bin/moon" -C "$out/lib/core" bundle --warn-list -a --target wasm-gc --quiet

              "$out/bin/moon" version --all
              "$out/bin/moonc" -v

              runHook postInstall
            '';

          meta = {
            description = "MoonBit 1.0 RC1 toolchain (${moonbitToolchain}) — moon/moonc/moonrun/moonx with bundled core";
            mainProgram = "moon";
            platforms = systems;
            sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
          };
        };

      # ----- Quint (Tier 2, spec verification; official standalone release binaries) -----
      # Quint publishes self-contained executables per platform (bundled JS +
      # node runtime), so no node_modules install is needed for the quint CLI itself.
      # ONE exception: `selune mars` Veil flows invoke `node <quint-bin-dir>/
      # veilProofs.js`, which the standalone binary does not embed as a file. The
      # npm dist's generator closure (veilProofs.js + veilItf.js + jsonHelper.js +
      # util.js and their 6 runtime deps, versions resolved from quint's own
      # package-lock.json at v0.35.0) is therefore installed next to the binary.
      quintNpmDist = {
        url = "https://registry.npmjs.org/@informalsystems/quint/-/quint-${quintVersion}.tgz";
        hash = "sha256-E4ymqUR79IVnXphsRDiNG6C/Btm3eRAjIU+vTWPO7X4=";
      };
      quintNpmDeps = {
        "@isaacs/fs-minipass" = {
          url = "https://registry.npmjs.org/@isaacs/fs-minipass/-/fs-minipass-4.0.1.tgz";
          hash = "sha512-wgm9Ehl2jpeqP3zw/7mo3kRHFp5MEDhqAdwy1fTGkHAwnkGOVsgpvQhL8B5n1qlb01jV3n/bI0ZfZp5lWA1k4w==";
        };
        "@sweet-monads/either" = {
          url = "https://registry.npmjs.org/@sweet-monads/either/-/either-3.2.0.tgz";
          hash = "sha512-n+nR0b60GRTKb+D76qhTf4NEBXU9zfpigYYEtKtSYbV+5+i5gxr9jFd64pYkY2O7hVsb/G7nspbAeFni/i1ltA==";
        };
        "@sweet-monads/interfaces" = {
          url = "https://registry.npmjs.org/@sweet-monads/interfaces/-/interfaces-3.3.0.tgz";
          hash = "sha512-66akGvjPD4lizQy+w4JSltJilc2w/QPdw8lPAniLJGHwyjmrw9xMJLx76Q/GDnbCU59Werses4aZJLWOlJrL5A==";
        };
        "@sweet-monads/maybe" = {
          url = "https://registry.npmjs.org/@sweet-monads/maybe/-/maybe-3.2.0.tgz";
          hash = "sha512-/t+K0D/kBfkYOkZaePEsrK868at0M9UIEVgehcM0xscrCSZhKWGteE41vl2XJQqh8WyiFo/mZ5y7eAPSYzS+pg==";
        };
        "bignumber.js" = {
          url = "https://registry.npmjs.org/bignumber.js/-/bignumber.js-9.1.2.tgz";
          hash = "sha512-2/mKyZH9K85bzOEfhXDBFZTGd1CTs+5IHpeFQo9luiBG7hghdC851Pj2WAhb6E3R6b9tZj/XKhbg4fum+Kepug==";
        };
        "chownr" = {
          url = "https://registry.npmjs.org/chownr/-/chownr-3.0.0.tgz";
          hash = "sha512-+IxzY9BZOQd/XuYPRmrvEVjF/nqj5kgT4kEq7VofrDoM1MxoRjEWkrCC3EtLi59TVawxTAn+orJwFQcrqEN1+g==";
        };
        "json-bigint" = {
          url = "https://registry.npmjs.org/json-bigint/-/json-bigint-1.0.0.tgz";
          hash = "sha512-SiPv/8VpZuWbvLSMtTDU8hEfrZWg/mH/nV/b4o0CYbSxu1UIQPLdwKOCIyLQX+VIPO5vrLX3i8qtqFyhdPSUSQ==";
        };
        "lodash" = {
          url = "https://registry.npmjs.org/lodash/-/lodash-4.17.23.tgz";
          hash = "sha512-LgVTMpQtIopCi79SJeDiP0TfWi5CNEc/L/aRdTh3yIvmZXTnheWpKjSZhnvMl8iXbC1tFg9gdHHDMLoV7CnG+w==";
        };
        "minipass" = {
          url = "https://registry.npmjs.org/minipass/-/minipass-7.1.3.tgz";
          hash = "sha512-tEBHqDnIoM/1rXME1zgka9g6Q2lcoCkxHLuc7ODJ5BxbP5d4c2Z5cGgtXAku59200Cx7diuHTOYfSBD8n6mm8A==";
        };
        "minizlib" = {
          url = "https://registry.npmjs.org/minizlib/-/minizlib-3.1.0.tgz";
          hash = "sha512-KZxYo1BUkWD2TVFLr0MQoM8vUUigWD3LlD83a/75BqC+4qE0Hb1Vo5v1FgcfaNXvfXzr+5EhQ6ing/CaBijTlw==";
        };
        "tar" = {
          url = "https://registry.npmjs.org/tar/-/tar-7.5.13.tgz";
          hash = "sha512-tOG/7GyXpFevhXVh8jOPJrmtRpOTsYqUIkVdVooZYJS/z8WhfQUX8RJILmeuJNinGAMSu1veBr4asSHFt5/hng==";
        };
        "yallist" = {
          url = "https://registry.npmjs.org/yallist/-/yallist-5.0.0.tgz";
          hash = "sha512-YgvUTfwqyc7UXVMrB+SImsVYSmTS8X/tSrtdNZMImM+n7+QTriRXyXim0mBrTXNeqzVF0KWGgHPeiyViFFrNDw==";
        };
      };
      quintPlatform = {
        x86_64-linux = "linux-amd64";
        aarch64-linux = "linux-arm64";
        aarch64-darwin = "macos-arm64";
      };
      quintHash = {
        linux-amd64 = "sha256:97168714b661bda7383383f1104e1482d2fc5bda245ac8f49d292c17464c0b39";
        linux-arm64 = "sha256:2f0cb3f6715303114b2a36f8c1fbe99bf7163929fd4caea754f5518249bd8ee4";
        macos-arm64 = "sha256:1d4a83e1a13d6b13a35a8b51a952ab16419e372ee7c3507b69e869abd1b0d7aa";
      };
      quintFor =
        pkgs:
        let
          platform = quintPlatform.${pkgs.stdenv.hostPlatform.system};
          # npm dist (for the veilProofs.js generator closure) + its 6 runtime deps.
          npmDist = pkgs.fetchurl quintNpmDist;
          npmDeps = builtins.mapAttrs (_name: spec: pkgs.fetchurl spec) quintNpmDeps;
        in
        pkgs.stdenv.mkDerivation {
          pname = "quint";
          version = quintVersion;
          src = pkgs.fetchurl {
            url = "https://github.com/quint-co/quint/releases/download/v${quintVersion}/quint-${platform}";
            hash = quintHash.${platform};
          };
          # Prebuilt ELF: on Linux, set the interpreter with a single patchelf
          # call. autoPatchelfHook is NOT used here: its multi-pass patchelf
          # rewrites relocate the PHDR table into the appended payload of the
          # bun-compiled executable and the binary segfaults (verified on
          # aarch64-linux). Interpreter-only is sufficient — readelf shows NEEDED
          # = glibc + libgcc_s, all of which live in nix glibc's lib dir and
          # resolve relative to the interpreter.
          nativeBuildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.patchelf ];
          dontUnpack = true;
          dontConfigure = true;
          dontBuild = true;
          installPhase =
            ''
              runHook preInstall
              install -m755 -D "$src" "$out/bin/quint"
              # Veil 2.0 proof generator: the standalone quint binary does not ship
              # veilProofs.js as a file, so install the npm dist generator closure
              # next to it (node resolves deps from $out/node_modules walking up
              # from $out/bin). Mirrors the npm-installed quint layout that
              # libs/mars expects (bin/veilProofs.js).
              mkdir -p "$out/npm-dist"
              tar -xf "${npmDist}" -C "$out/npm-dist"
              cp "$out/npm-dist/package/dist/src/veilProofs.js" \
                 "$out/npm-dist/package/dist/src/veil.js" \
                 "$out/npm-dist/package/dist/src/veilItf.js" \
                 "$out/npm-dist/package/dist/src/jsonHelper.js" \
                 "$out/npm-dist/package/dist/src/config.js" \
                 "$out/npm-dist/package/dist/src/download.js" \
                 "$out/npm-dist/package/dist/src/util.js" \
                 "$out/bin/"
              rm -rf "$out/npm-dist"
            ''
            + builtins.concatStringsSep "\n" (
              builtins.attrValues (
                builtins.mapAttrs (
                  name: _spec: ''
                    mkdir -p "$out/node_modules/${name}"
                    tar -xf "${npmDeps.${name}}" -C "$out/node_modules/${name}" --strip-components=1
                  ''
                ) quintNpmDeps
              )
            )
            + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
              patchelf --set-interpreter "$(ls ${pkgs.stdenv.cc.libc}/lib/ld-linux-*.so*)" "$out/bin/quint"
              chmod 0555 "$out/bin/quint"
            ''
            + ''
              runHook postInstall
            '';
          doInstallCheck = true;
          installCheckPhase = ''
            "$out/bin/quint" --version
          '';
          meta = {
            description = "Quint ${quintVersion} — CLI for the Quint specification language (Veil 2.0 / Lean 4 proof backend)";
            mainProgram = "quint";
            license = lib.licenses.asl20;
            platforms = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
            sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
          };
        };

      # ----- The Selûne CLI tool stack (everything except MoonBit, which lives in ~/.moon) -----
      seluneToolsFor =
        system: pkgs:
        pkgs.buildEnv {
          name = "selune-tools";
          paths =
            [
              pkgs.git
              pkgs.jq
              pkgs.curl
              pkgs.unzip
              pkgs.xz
              pkgs.gnumake
              pkgs.just
              pkgs.nodejs_26
              pkgs.sqlite
              pkgs.tree-sitter
              pkgs.z3
              pkgs.cvc5
              pkgs.lean4
              # elan after lean4 so `lean`/`lake` resolve to nix lean4; elan is
              # on PATH only so `quint veil` picks the nix-native elan instead of
              # downloading the official one (whose binaries need /lib/ld-linux
              # and break on NixOS-style systems).
              # lib.lowPrio (meta.priority = 10): elan ships proxy shims for
              # `lean`/`lake`; without a lower precedence they collide with
              # lean4's real binaries at the default priority (5) and pkgs.buildEnv
              # refuses to build `selune-tools` (equal-priority file collision).
              # (NB: nixpkgs naming is inverted — lower priority number wins, so
              # `lowPrio` = priority 10 = loses.) lean4 takes `bin/lean`/`bin/lake`
              # exactly like PATH order does in the devshell, while `elan` itself
              # stays on PATH — and collision detection stays on for every other path.
              (lib.lowPrio pkgs.elan)
              (quintFor pkgs)
            ]
            ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
              # Linux C/C++ toolchain: clang (LLVM 21.1.8) wrapped with libc++
              # instead of gcc's libstdc++. The cvc5 static libraries inside
              # quint's Veil workspace are libc++-ABI (std::__1); with the default
              # gcc-ABI wrapper its ffi.o gets std::__cxx11 mangling and the
              # linked libcvc5_cvc5.so fails to load (undefined symbols).
              pkgs.libcxxStdenv.cc
              pkgs.bubblewrap
            ];
          meta = {
            description = "Selûne Tier 1 + Tier 2 CLI tool stack (git, node 26.13.1, sqlite3, tree-sitter, z3, cvc5, Lean 4.35.0, Quint 0.35.0)";
            platforms = [ system ];
          };
        };

      # ----- Full devshell -----
      devShellFor =
        system: pkgs:
        let
          moonbit = moonbitFor system pkgs;
        in
        pkgs.mkShell {
          name = "selune";
          packages = (seluneToolsFor system pkgs).paths;

          shellHook =
            ''
              # Tier 0 — MoonBit: ~/.moon/bin takes precedence exactly like ./bin/selune does.
              export PATH="$HOME/.moon/bin:$PATH"
            ''
            + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
              # Veil 2.0 (quint veil): lake links libcvc5_cvc5.so from cvc5 static
              # libs that reference libc++ (std::__1) symbols. The link is driven
              # in C mode (leanc), so -lc++/-lc++abi must be added explicitly to
              # make the shared library self-contained on Linux.
              export NIX_LDFLAGS="''${NIX_LDFLAGS:+$NIX_LDFLAGS }-lc++ -lc++abi"
            ''
            + ''
            # Bootstrap ~/.moon from the pinned nix package only when the user has
            # no install (an existing install wins; re-provision: rm -rf ~/.moon).
            if [ ! -x "$HOME/.moon/bin/moon" ]; then
              mkdir -p "$HOME/.moon"
              ln -sfn "${moonbit}/bin" "$HOME/.moon/bin"
              ln -sfn "${moonbit}/lib" "$HOME/.moon/lib"
              ln -sfn "${moonbit}/include" "$HOME/.moon/include"
              ln -sfn "${moonbit}/share" "$HOME/.moon/share"
              echo "[selune] bootstrapped ~/.moon from nix-pinned MoonBit ${moonbitToolchain}"
            fi
            # Mooncakes registry index (needed even for --frozen with vendored .mooncakes).
            if [ ! -d "$HOME/.moon/registry" ]; then
              "$HOME/.moon/bin/moon" update
            fi

            # Tier 2 — Veil 2.0 workspace (one-time, downloads elan/Lean and builds
            # Veil with lake; not run automatically because it needs network).
            if [ ! -d "''${QUINT_HOME:-$HOME/.quint}/veil" ]; then
              echo "[selune] Veil 2.0 not initialized — run: quint veil install  (one-time, network)"
            fi
          '';
        };
    in
    {
      packages = forAllSystems (
        system: pkgs: {
          moonbit = moonbitFor system pkgs;
          quint = quintFor pkgs;
          selune-tools = seluneToolsFor system pkgs;
          default = self.packages.${system}.selune-tools;
        }
      );

      devShells = forAllSystems (
        system: pkgs: {
          default = devShellFor system pkgs;
        }
      );
    };
}
