{
  description = "Enyxma Record: Zero-copy GPU screen recorder daemon, CLI, and PipeWire RNNoise module";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      defaultPackage = system: self.packages.${system}.default;
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          runtimePath = pkgs.lib.makeBinPath [
            pkgs.gpu-screen-recorder
            pkgs.slurp
            pkgs.libnotify
            pkgs.wl-clipboard
          ];
        in
        {
          default = pkgs.rustPlatform.buildRustPackage {
            pname = "enyxma-record";
            version = "0.1.0";
            src = ./.;

            cargoLock = {
              lockFile = ./Cargo.lock;
            };

            nativeBuildInputs = [ pkgs.makeWrapper ];

            postInstall = ''
              for binName in enyxma-recordd enyxma-record enyxma-record-hook; do
                wrapProgram "$out/bin/$binName" \
                  --prefix PATH : "/run/wrappers/bin:/run/current-system/sw/bin" \
                  --suffix PATH : "${runtimePath}"
              done
            '';

            meta = {
              description = "Zero-copy GPU screen recorder daemon and CLI for Enyxma OS and Wayland";
              license = pkgs.lib.licenses.gpl3Plus;
              platforms = pkgs.lib.platforms.linux;
              mainProgram = "enyxma-record";
            };
          };
        });

      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          default = pkgs.mkShell {
            name = "enyxma-record-dev";
            nativeBuildInputs = [
              pkgs.cargo
              pkgs.rustc
              pkgs.rustfmt
              pkgs.clippy
              pkgs.just
              pkgs.gitleaks
              pkgs.gpu-screen-recorder
              pkgs.slurp
              pkgs.libnotify
              pkgs.wl-clipboard
            ];
          };
        });

      nixosModules.default = import ./nix/nixos-module.nix {
        inherit defaultPackage;
      };

      homeManagerModules.default = import ./nix/hm-module.nix {
        inherit defaultPackage;
      };
    };
}

