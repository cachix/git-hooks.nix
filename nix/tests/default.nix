{ pkgs, run }:
{
  installation-test = pkgs.callPackage ./installation.nix { inherit run; };
  hook-config-test = pkgs.callPackage ./hook-config.nix { inherit run; };
  hook-runner-switch-test = pkgs.callPackage ./hook-runner-switch.nix { inherit run; };
}
