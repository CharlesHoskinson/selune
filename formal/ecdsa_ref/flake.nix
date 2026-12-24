{
  description = "Pinned MoonBit environment for Selune ECDSA reference comparisons";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/d9479961b0aad699cf4ab2f6b5b4d8751dabeaea";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      lock = (builtins.fromTOML (builtins.readFile ../../toolchain.lock)).moonbit;
      release = lock.toolchain;
      versionPath = builtins.replaceStrings [ "+" ] [ "%2B" ] release;
      baseUrl = "https://cli.moonbitlang.com";
      toolchainTar = pkgs.fetchurl {
        url = "${baseUrl}/binaries/${versionPath}/moonbit-linux-x86_64.tar.gz";
        sha256 = lock.archive_sha256_linux_x86_64;
      };
      coreTar = pkgs.fetchurl {
        url = "${baseUrl}/cores/core-${versionPath}.tar.gz";
        sha256 = lock.core_archive_sha256;
      };
      moonbit = pkgs.stdenv.mkDerivation {
        pname = "moonbit-toolchains";
        version = release;
        src = toolchainTar;
        sourceRoot = ".";
        nativeBuildInputs = [ pkgs.autoPatchelfHook ];
        buildInputs = [ pkgs.stdenv.cc.cc.lib ];
        installPhase = ''
          mkdir -p "$out"
          cp -a ./* "$out/"
          chmod +x "$out"/bin/*
          rm "$out"/bin/internal/tcc
          ln -s ${pkgs.tinycc.out}/bin/tcc "$out"/bin/internal/tcc
        '';
      };
      core = pkgs.runCommand "moonbit-core-${release}" { } ''
        mkdir -p "$out"
        tar -xzf ${coreTar} -C "$out"
      '';
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = [ moonbit pkgs.elan pkgs.git pkgs.hyperfine pkgs.clang pkgs.jq ];
        shellHook = ''
          export MOON_CORE_OVERRIDE=${core}/core
          export MOON_TOOLCHAIN_ROOT=${moonbit}
        '';
      };
    };
}
