# Test that installing the hooks from a linked worktree doesn't block commits in checkouts without a config.
{ run, runCommand, git, pre-commit, prek }:
let
  testPackage = package:
    let
      shellHook = (run {
        src = null;
        addGcRoot = false;
        inherit package;
        hooks.reject = { enable = true; entry = "false"; always_run = true; pass_filenames = false; };
      }).shellHook;
    in
    ''
      cd "$(mktemp -d)"
      git init -q main
      git -C main commit -q --allow-empty -m init
      git -C main worktree add -q ../linked
      cd linked
      ${shellHook}

      # Run the hook with bash, since the sandbox has no /usr/bin/env for its shebang.
      hook=../main/.git/hooks/pre-commit

      echo "${package.pname}: the hook still runs where the shell was entered"
      if bash "$hook"; then
        echo "Expected the hook to fail."
        exit 1
      fi

      echo "${package.pname}: the hook is skipped where there is no config"
      cd ../main
      test ! -e .pre-commit-config.yaml
      bash .git/hooks/pre-commit
    '';
in
runCommand "linked-worktree-test" { nativeBuildInputs = [ git ]; } ''
  set -euo pipefail

  export HOME=$(mktemp -d)
  git config --global user.name test
  git config --global user.email test@example.com

  ${testPackage pre-commit}
  ${testPackage prek}

  echo "success" > $out
''
