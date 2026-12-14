{ inputs, pkgs, ... }:

let
  system = pkgs.stdenv.hostPlatform.system;
in
{
  home.packages = with pkgs; [
    rustc
    cargo
    rustfmt
    clippy
    rust-analyzer
    cargo-watch
    cargo-edit
    restic
    hdparm
    typst
    python3
    uv
    inkscape
    # CUDA/OptiX for the GTX 1650; Cycles kernels built for sm_75 only to keep build time down
    ((blender.override { cudaSupport = true; }).overrideAttrs (old: {
      cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCYCLES_CUDA_BINARIES_ARCH=sm_75" ];
    }))
    gnome-calculator

    (obsidian.override { electron = electron_42; }) # electron 43 renders a black window
    go
    bun
    github-cli
    fd
    wl-clipboard
    simplex-chat-desktop
    inputs.claude-code-nix.packages.${system}.default
  ];
}
