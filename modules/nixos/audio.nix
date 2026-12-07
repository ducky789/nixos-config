{ pkgs, ... }:
{
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    jack.enable = true;

    # vc_out: vvc's output sink. vc_mic: virtual mic for Discord, carrying only vc_out (no physical mic)
    extraConfig.pipewire."90-voicechanger" = {
      "context.modules" = [
        {
          name = "libpipewire-module-loopback";
          args = {
            "node.description" = "VoiceChanger";
            "capture.props" = {
              "node.name" = "vc_out";
              "node.description" = "VC Out (vvc output)";
              "media.class" = "Audio/Sink";
              "audio.position" = [ "MONO" ];
            };
            "playback.props" = {
              "node.name" = "vc_mic";
              "node.description" = "VC Mic (converted voice)";
              "media.class" = "Audio/Source";
              "audio.position" = [ "MONO" ];
            };
          };
        }
      ];
    };
  };

  environment.systemPackages = [ pkgs.pavucontrol ];
}
