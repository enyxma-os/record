{
  description = "Enyxma Record: Zero-copy GPU screen recorder daemon, CLI, and PipeWire RNNoise module";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    quickshell = {
      url = "git+https://git.outfoxxed.me/outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, quickshell }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      defaultPackage = system: self.packages.${system}.default;
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          qsPkg = if pkgs ? quickshell then pkgs.quickshell else quickshell.packages.${system}.default;
          runtimePath = pkgs.lib.makeBinPath [
            pkgs.coreutils
            pkgs.gpu-screen-recorder
            pkgs.slurp
            pkgs.libnotify
            pkgs.wl-clipboard
            pkgs.xdg-utils
            pkgs.util-linux
            qsPkg
          ];
        in
        {
          default = pkgs.rustPlatform.buildRustPackage {
            pname = "enyxma-record";
            version = "0.3.1";
            src = ./.;

            cargoLock = {
              lockFile = ./Cargo.lock;
            };

            nativeBuildInputs = [ pkgs.makeWrapper ];

            postInstall = ''
              mkdir -p "$out/share/enyxma-record"
              cp -r ui/studio "$out/share/enyxma-record/studio"
              cp -r ui/bar-plugin "$out/share/enyxma-record/bar-plugin"

              cat > "$out/bin/enyxma-record-studio" << EOF
              #!/usr/bin/env bash
              set -euo pipefail
              unset QS_CONFIG_PATH
              lock="\''${XDG_RUNTIME_DIR:-/tmp}/enyxma-record-studio-\$(id -u).lock"
              exec ${pkgs.util-linux}/bin/flock --close -n "\$lock" ${qsPkg}/bin/quickshell -p "$out/share/enyxma-record/studio/shell.qml" "\$@"
              EOF
              chmod +x "$out/bin/enyxma-record-studio"

              for binName in enyxma-recordd enyxma-record-hook enyxma-record-studio; do
                wrapProgram "$out/bin/$binName" \
                  --prefix PATH : "$out/bin:/run/wrappers/bin:/run/current-system/sw/bin" \
                  --suffix PATH : "${runtimePath}"
              done

              wrapProgram "$out/bin/enyxma-record" \
                --prefix PATH : "$out/bin:/run/wrappers/bin:/run/current-system/sw/bin" \
                --suffix PATH : "${runtimePath}" \
                --set ENYXMA_RECORD_STUDIO_QML "$out/share/enyxma-record/studio/shell.qml"
            '';

            meta = {
              description = "Zero-copy GPU screen recorder daemon, Studio UI, and CLI for Enyxma OS and Wayland";
              license = pkgs.lib.licenses.gpl3Plus;
              platforms = pkgs.lib.platforms.linux;
              mainProgram = "enyxma-record";
            };
          };
        });

      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          qsPkg = if pkgs ? quickshell then pkgs.quickshell else quickshell.packages.${system}.default;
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
              pkgs.xdg-utils
              pkgs.util-linux
              pkgs.kdePackages.qtdeclarative
              qsPkg
            ];
          };
        });

      nixosModules.default = import ./nix/nixos-module.nix {
        inherit defaultPackage;
      };

      homeManagerModules.default = import ./nix/hm-module.nix {
        inherit defaultPackage;
      };

      checks = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in {
          ui-contract = pkgs.runCommand "enyxma-record-ui-contract" { } ''
            test -f ${./ui/bar-plugin/Main.qml}
            test -f ${./ui/studio/shell.qml}
            test -f ${./ui/studio/RecordTheme.qml}
            test -f ${./ui/studio/StudioCard.qml}
            grep -q 'd.styleProfile === "solid"' ${./ui/studio/RecordTheme.qml}
            grep -q 'd.styleProfile === "solid"' ${./ui/bar-plugin/Main.qml}
            touch $out
          '';
        }
      );
    };
}

