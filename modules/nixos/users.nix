{ pkgs, username, ... }:

{
  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
    shell = pkgs.nushell;
  };

  environment.variables = {
    EDITOR = "hx";
    VISUAL = "hx";
  };
}
