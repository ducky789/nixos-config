{ inputs, ... }:
{
  # analyzer: language percentages / LOC per project. Update with `nix flake update analyzer`
  imports = [ inputs.analyzer.nixosModules.default ];

  programs.analyzer.enable = true;
}
