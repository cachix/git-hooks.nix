{ pkgs, run }:
{
  installation-test = pkgs.callPackage ./installation.nix { inherit run; };
  linked-worktree-test = pkgs.callPackage ./linked-worktree.nix { inherit run; };
  hook-config-test = pkgs.callPackage ./hook-config.nix { inherit run; };
}
