{ inputs, ... }:
{
  # repo-viewer: read-only web viewer for the Git repo in the current directory.
  # CLI only (no services.repo-viewer.instances). Update with `nix flake update repo-viewer`
  imports = [ inputs.repo-viewer.nixosModules.default ];

  services.repo-viewer.enable = true;
}
