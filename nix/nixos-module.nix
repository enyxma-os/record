{ defaultPackage }:
{ config, lib, pkgs, ... }:

let
  cfg = config.enyxma.record;
in
{
  options.enyxma.record = {
    enable = lib.mkEnableOption "Enyxma Record GPU-accelerated screen recorder";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPackage pkgs.stdenv.hostPlatform.system;
      description = "Enyxma Record package providing enyxma-recordd, enyxma-record, and enyxma-record-hook.";
    };

    systemd.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Run enyxma-recordd as a systemd user service.";
    };

    studio.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Keep Enyxma Record Quickshell Studio panel resident in RAM at idle (false = on-demand launch with 0 MB idle RAM).";
    };

    barPlugin.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install Enyxma Shell top-bar recording indicator plugin under ~/.config/enyxma/plugins/record.";
    };

    noiseSuppression = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable passive PipeWire RNNoise virtual microphone (rnnoise_source) with 0% idle CPU.";
      };

      vadThreshold = lib.mkOption {
        type = lib.types.number;
        default = 85.0;
        description = "Voice activity detection threshold percentage for RNNoise LADSPA plugin.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    programs.gpu-screen-recorder.enable = lib.mkDefault true;

    environment.systemPackages = [ cfg.package ];

    environment.etc."xdg/enyxma/plugins/record" = lib.mkIf cfg.barPlugin.enable {
      source = "${cfg.package}/share/enyxma-record/bar-plugin";
    };

    systemd.user.tmpfiles.rules = lib.mkIf cfg.barPlugin.enable [
      "d %h/.config/enyxma/plugins 0755 - - -"
      "L+ %h/.config/enyxma/plugins/record - - - - /etc/xdg/enyxma/plugins/record"
    ];

    systemd.user.services.enyxma-recordd = lib.mkIf cfg.systemd.enable {
      description = "Enyxma Record GPU Screen Recorder Daemon";
      partOf = [ "graphical-session.target" ];
      requisite = [ "graphical-session.target" ];
      after = [ "graphical-session.target" "pipewire.service" ];
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = "${cfg.package}/bin/enyxma-recordd";
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };

    systemd.user.services.enyxma-record-studio = lib.mkIf cfg.studio.enable {
      description = "Enyxma Record Quickshell Studio Overlay";
      partOf = [ "graphical-session.target" ];
      requisite = [ "graphical-session.target" ];
      after = [ "graphical-session.target" "wayland-wm.service" "enyxma-recordd.service" ];
      wantedBy = [ "graphical-session.target" ];
      unitConfig = {
        StartLimitIntervalSec = 60;
        StartLimitBurst = 5;
      };
      serviceConfig = {
        ExecStart = "${cfg.package}/bin/enyxma-record-studio";
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };

    services.pipewire.extraLadspaPackages = lib.mkIf cfg.noiseSuppression.enable [
      pkgs.rnnoise-plugin.ladspa
    ];

    services.pipewire.extraConfig.pipewire = lib.mkIf cfg.noiseSuppression.enable {
      "90-enyxma-rnnoise" = {
        "context.modules" = [
          {
            name = "libpipewire-module-filter-chain";
            args = {
              "node.description" = "Enyxma RNNoise Mic";
              "media.name" = "Enyxma RNNoise Mic";
              "filter.graph" = {
                nodes = [
                  {
                    type = "ladspa";
                    name = "rnnoise";
                    plugin = "${pkgs.rnnoise-plugin.ladspa}/lib/ladspa/librnnoise_ladspa.so";
                    label = "noise_suppressor_mono";
                    control = {
                      "VAD Threshold (%)" = cfg.noiseSuppression.vadThreshold;
                      "VAD Grace Period (ms)" = 200;
                      "Retroactive VAD Grace (ms)" = 0;
                    };
                  }
                ];
              };
              "capture.props" = {
                "node.name" = "capture.enyxma_rnnoise";
                "node.passive" = true;
                "audio.rate" = 48000;
              };
              "playback.props" = {
                "node.name" = "rnnoise_source";
                "media.class" = "Audio/Source";
                "audio.rate" = 48000;
              };
            };
          }
        ];
      };
    };
  };
}

