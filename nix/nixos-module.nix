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

