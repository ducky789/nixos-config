{ inputs, ... }:
{
  # vvc (own voice changer). To update: commit in voicechanger, then `nix flake update vvchanger`
  imports = [ inputs.vvchanger.nixosModules.default ];

  # llama-cpp-cuda is unstable-only; build it for sm_75 alone to keep build time down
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
