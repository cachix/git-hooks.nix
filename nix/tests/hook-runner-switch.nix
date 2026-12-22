# Test that switching the hook runner (`package`) between pre-commit and prek replaces the old runner's hooks
# and leaves everything else alone.
{ run, runCommand, git, pre-commit, prek }:
let
  # Shell code that tests switching the hook runner from `old` to `new`. Each test starts in a fresh repo.
  #
  # testSwitch :: { old :: Derivation, new :: Derivation } -> String
  testSwitch = { old, new }:
    let
      # Shell code to install git hooks, like what would happen if one were to enter a dev shell in the current
      # directory.
      #
      # `package` is the package whose hooks we are installing, to test migration between packages providing
      # distinct interfaces to the same hooks. (Example: switching from `pre-commit` to `prek` as the provider of
      # pre-commit hooks.)
      #
      # We also install a `dummy` hook for a customizable git stage, because git-hooks.nix only installs a git hook
      # for a stage that some enabled hook runs on. Choosing that stage lets us ensure we don't disrupt other hooks
      # during migrations.
      #
      # install :: { package :: Derivation, dummy-stage :: String, entry :: String ? "true" } -> String
      install = { package, dummy-stage, entry ? "true" }: ''
        # The installation script only runs when this symlink's target changes. Deleting it makes every install run,
        # even one whose config is the same as the last install's.
        rm -f .pre-commit-config.yaml
        ${(run {
          src = null;
          addGcRoot = false;
          inherit package;
          hooks.dummy = { enable = true; inherit entry; stages = [ dummy-stage ]; };
        }).shellHook}
      '';
    in
    ''
      echo "${old.pname} to ${new.pname}: replaces the hooks"
      cd "$(mktemp -d)"; git init -q repo; cd repo
      ${install { package = old; dummy-stage = "pre-commit"; }}
      ${install { package = new; dummy-stage = "pre-commit"; }}
      assertHooks "pre-commit=${new.pname}"


      echo "${old.pname} to ${new.pname}: keeps a hand-written hook"
      cd "$(mktemp -d)"; git init -q repo; cd repo
      printf '#!/bin/sh\n# hand-written\n' > .git/hooks/pre-commit
      chmod +x .git/hooks/pre-commit
      ${install { package = old; dummy-stage = "pre-commit"; }}
      ${install { package = new; dummy-stage = "pre-commit"; }}
      assertHooks "pre-commit=${new.pname} pre-commit.legacy=hand-written"


      echo "${old.pname} to ${new.pname}: restores a hand-written hook when its stage is dropped"
      cd "$(mktemp -d)"; git init -q repo; cd repo
      printf '#!/bin/sh\n# hand-written\n' > .git/hooks/pre-push
      chmod +x .git/hooks/pre-push
      ${install { package = old; dummy-stage = "pre-push"; }}
      ${install { package = new; dummy-stage = "pre-commit"; }}
      assertHooks "pre-commit=${new.pname} pre-push=hand-written"


      echo "${old.pname} to ${new.pname}: switches from a linked worktree"
      cd "$(mktemp -d)"; git init -q repo; cd repo
      git -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m init

      # Previous versions of `git-hooks.nix` set `core.hooksPath`, so this test ensures
      # that migration correctly removes it.
      git config --local core.hooksPath .git/hooks
      git worktree add -q ../worktree
      ${install { package = old; dummy-stage = "pre-commit"; }}
      cd ../worktree
      ${install { package = new; dummy-stage = "pre-commit"; entry = "touch .hook-ran"; }}
      cd ../repo
      assertHooks "pre-commit=${new.pname}"
      if git config --get core.hooksPath; then
        echo "Expected core.hooksPath to be unset."
        exit 1
      fi
      cd ../worktree
      touch file && git add file
      git -c user.name=test -c user.email=test@example.com commit -q -m "test worktree hook"
      test -f .hook-ran


      echo "${old.pname} to ${new.pname}: hooks run in a worktree after installing from the main checkout"
      cd "$(mktemp -d)"; git init -q repo; cd repo
      git -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m init
      git worktree add -q ../worktree
      cd ../worktree
      ${install { package = old; dummy-stage = "pre-commit"; entry = "touch .hook-ran"; }}
      cd ../repo
      ${install { package = new; dummy-stage = "pre-commit"; entry = "touch .hook-ran"; }}
      cd ../worktree
      touch file && git add file
      git -c user.name=test -c user.email=test@example.com commit -q -m "test worktree hook"
      test -f .hook-ran


      echo "${old.pname} to ${new.pname}: bare repo worktree"
      cd "$(mktemp -d)"
      git init -q --bare repo.git
      git -C repo.git worktree add -q --orphan -b main ../worktree
      cd worktree
      ${install { package = old; dummy-stage = "pre-commit"; }}
      ${install { package = new; dummy-stage = "pre-commit"; entry = "touch .hook-ran"; }}
      touch file && git add file
      git -c user.name=test -c user.email=test@example.com commit -q -m "test bare worktree hook"
      test -f .hook-ran
    '';
in
runCommand "hook-runner-switch-test" { nativeBuildInputs = [ git ]; } ''
  set -euo pipefail

  export HOME=$(mktemp -d)

  # assertHooks <expected>
  # Fails unless the files in .git/hooks, other than git's samples, are exactly <expected>: space-separated
  # "<file>=<who wrote it>" pairs, sorted by file name.
  assertHooks() {
    local file writer found=()
    for file in $(find .git/hooks -type f ! -name '*.sample' | sort); do
      if grep -q '^# File generated by pre-commit:' "$file"; then writer=pre-commit
      elif grep -q '^# File generated by prek:' "$file"; then writer=prek
      elif grep -q '^# hand-written$' "$file"; then writer=hand-written
      else writer=unknown
      fi
      found+=("$(basename "$file")=$writer")
    done
    local actual="''${found[*]}"
    if [ "$1" != "$actual" ]; then
      echo "Expected hooks to be '$1' but found '$actual'."
      exit 1
    fi
  }

  ${testSwitch { old = pre-commit; new = prek; }}
  ${testSwitch { old = prek; new = pre-commit; }}

  echo "success" > $out
''
