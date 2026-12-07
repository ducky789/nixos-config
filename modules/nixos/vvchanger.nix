{ inputs, ... }:
{
  # vvc (自作ボイスチェンジャー)。出力先 vc_out は audio.nix で定義。
  # 更新: voicechanger 側でコミット → nix flake update vvchanger
  imports = [ inputs.vvchanger.nixosModules.default ];

  # nixos-26.05 には llama-cpp-cuda が無い (unstable のみ) ので補う。
  # GPU は sm_75 だけに絞ってビルド時間を抑える。
  nixpkgs.overlays = [
    (_final: prev: {
      llama-cpp-cuda = (prev.llama-cpp.override { cudaSupport = true; }).overrideAttrs (old: {
        cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_CUDA_ARCHITECTURES=75" ];
      });
    })
  ];

  services.vvchanger = {
    enable = true;
    acceleration = "cuda";
    cudaArchitectures = "75";
  };
}
