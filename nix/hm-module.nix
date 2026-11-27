{ defaultPackage }:
{ config, lib, pkgs, ... }:

let
  cfg = config.enyxma.record;
  jsonFormat = pkgs.formats.json { };
  defaultSettingsFile = jsonFormat.generate "enyxma-record-defaults.json" cfg.settings;
in
{
  options.enyxma.record = {
    enable = lib.mkEnableOption "Enyxma Record user service and CLI";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPackage pkgs.stdenv.hostPlatform.system;
      description = "Enyxma Record package.";
    };

    systemd.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Run enyxma-recordd as a systemd user service.";
    };

    settings = lib.mkOption {
      type = jsonFormat.type;
      default = { };
      description = "Initial declarative ~/.config/enyxma/record.json seed (written only if missing).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    home.activation.enyxmaRecordSeed = lib.mkIf (cfg.settings != { }) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        CFG_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/enyxma"
        CFG_FILE="$CFG_DIR/record.json"
        if [ ! -f "$CFG_FILE" ]; then
          mkdir -p "$CFG_DIR"
          cp "${defaultSettingsFile}" "$CFG_FILE"
          chmod u+w "$CFG_FILE"
        fi
      ''
    );

    systemd.user.services.enyxma-recordd = lib.mkIf cfg.systemd.enable {
      Unit = {
        Description = "Enyxma Record GPU Screen Recorder Daemon";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" "pipewire.service" ];
      };
      Service = {
        # NoNewPrivileges must stay unset so /run/wrappers/bin/gsr-kms-server can inherit cap_sys_admin+ep.
        ExecStart = "${cfg.package}/bin/enyxma-recordd";
        Restart = "on-failure";
        RestartSec = "2s";
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}

