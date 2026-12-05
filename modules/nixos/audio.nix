{ pkgs, ... }:
{
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    jack.enable = true;

    # vvc の出力先 (vc_out) と、Discord が選ぶ仮想マイク (vc_mic)。
    # vc_mic に流れるのは vc_out に出た音だけで、物理マイクの音は入らない。
    extraConfig.pipewire."90-voicechanger" = {
      "context.modules" = [
        {
          name = "libpipewire-module-loopback";
          args = {
            "node.description" = "VoiceChanger";
            "capture.props" = {
              "node.name" = "vc_out";
              "node.description" = "VC Out (vvc の出力先)";
              "media.class" = "Audio/Sink";
              "audio.position" = [ "MONO" ];
            };
            "playback.props" = {
              "node.name" = "vc_mic";
              "node.description" = "VC Mic (変換後の声)";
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
