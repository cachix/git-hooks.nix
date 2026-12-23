# Test that the php-cs-fixer hook accepts several files, with and without extra arguments.
{ linkFarm, runCommand, run }:
let
  src = runCommand "php-cs-fixer-test-src" { } ''
    mkdir $out
    printf '<?php\n\n$a = [1, 2];\n' | tee $out/a.php > "$out/b c.php"
    cat > $out/.php-cs-fixer.dist.php <<'EOF'
    <?php

    return (new PhpCsFixer\Config())->setRules(['array_syntax' => ['syntax' => 'short']]);
    EOF
  '';
in
linkFarm "php-cs-fixer-test" {
  default = run {
    inherit src;
    hooks.php-cs-fixer.enable = true;
  };
  args = run {
    inherit src;
    hooks.php-cs-fixer = {
      enable = true;
      args = [ "--rules" "@PSR12" ];
    };
  };
}
