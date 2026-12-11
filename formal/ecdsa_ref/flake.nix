{
  description = "Pinned MoonBit environment for Selune ECDSA reference comparisons";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/d9479961b0aad699cf4ab2f6b5b4d8751dabeaea";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      release = "v1.0.0-rc1+3c0520448+ccd306a";
      baseUrl = "https://github.com/moonbit-community/moonbit-overlay/releases/download/v1.0.0-rc1%2B3c0520448%2Bccd306a";
      toolchainTar = pkgs.fetchurl {
        url = "${baseUrl}/moonbit-linux-x86_64.tar.gz";
        hash = "sha256-ETUnqQN/4S5GPmrB52mBFr9wNzAkMJYyjkrH4ndDB8A=";
      };
      coreTar = pkgs.fetchurl {
        url = "${baseUrl}/moonbit-core.tar.gz";
        hash = "sha256-o/fYLxGV4orZqte5uLTLykkMv4FGswajduo766QXN1E=";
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
