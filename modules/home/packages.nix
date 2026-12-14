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
    blender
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
