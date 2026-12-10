{ config, lib, pkgs, hookModule, ... }:
let
  inherit (config) hooks tools settings;
  cfg = config;
  inherit (lib) flatten mapAttrs mapAttrsToList mkDefault mkOption mkEnableOption mkRemovedOptionModule mkRenamedOptionModule types;

  toml = pkgs.formats.toml { };

  cargoManifestPathArg =
    lib.optionalString
      (settings.rust.cargoManifestPath != null)
      "--manifest-path ${lib.escapeShellArg settings.rust.cargoManifestPath}";

  mkCmdArgs = predActionList:
    lib.concatStringsSep
      " "
      (builtins.foldl'
        (acc: entry:
          acc ++ lib.optional (builtins.elemAt entry 0) (builtins.elemAt entry 1))
        [ ]
        predActionList);

  migrateBinPathToPackage = hook: binPath:
    if hook.settings.binPath == null
    then "${hook.package}${binPath}"
    else hook.settings.binPath;
in
{
  imports =
    # Rename `settings.<name>.package` to `hooks.<name>.package`
    map (name: mkRenamedOptionModule [ "settings" name "package" ] [ "hooks" name "package" ]) [ "alejandra" "eclint" "flynt" "mdl" "treefmt" ]
    # These options were renamed in 20fbe2c9731810b1020572a2cb6cbf64e3dd3873 to avoid shadowing
    ++ map (name: mkRenamedOptionModule [ "settings" name "config" ] [ "hooks" name "settings" "configuration" ]) [ "lua-ls" "markdownlint" "typos" "vale" ]
    ++ [
      (mkRemovedOptionModule [ "settings" "yamllint" "relaxed" ] ''
        This option has been removed. Use `hooks.yamllint.settings.preset = "relaxed"`.
      '')
      (mkRemovedOptionModule [ "typos" "settings" "configuration" ] ''
        This option has been removed. Use `hooks.typos.settings.config`, which is a structured attrs, instead.
      '')
    ]
    # Manually rename options that had a package or a config option
    ++ flatten (mapAttrsToList (name: map (o: mkRenamedOptionModule [ "settings" name o ] [ "hooks" name "settings" o ])) {
      "alejandra" = [ "check" "exclude" "threads" "verbosity" ];
      "eclint" = [ "fix" "summary" "color" "exclude" "verbosity" ];
      "flynt" = [ "aggressive" "binPath" "dry-run" "exclude" "fail-on-change" "line-length" "no-multiline" "quiet" "string" "transform-concats" "verbose" ];
      "mdl" = [ "configPath" "git-recurse" "ignore-front-matter" "json" "rules" "rulesets" "show-aliases" "warnings" "skip-default-ruleset" "style" "tags" "verbose" ];
      "lua-ls" = [ "checklevel" ];
      "typos" = [ "binary" "color" "configPath" "diff" "exclude" "format" "hidden" "ignored-words" "locale" "no-check-filenames" "no-check-files" "no-unicode" "quiet" "verbose" "write" ];
      "vale" = [ "configPath" "flags" ];
      "yamllint" = [ "configPath" ];
    })
    # Rename `rome` hook to `biome`, since `biome` was being used in both hooks
    ++ [ (mkRenamedOptionModule [ "settings" "rome" ] [ "hooks" "biome" "settings" ]) ]
    # Rename the remaining `settings.<name>` to `hooks.<name>.settings`
    ++ map (name: mkRenamedOptionModule [ "settings" name ] [ "hooks" name "settings" ])
      [ "ansible-lint" "autoflake" "biome" "clippy" "cmake-format" "credo" "deadnix" "denofmt" "denolint" "dune-fmt" "eslint" "flake8" "headache" "hlint" "hpack" "isort" "latexindent" "lychee" "mkdocs-linkcheck" "mypy" "nixfmt" "ormolu" "php-cs-fixer" "phpcbf" "phpcs" "phpstan" "prettier" "psalm" "pylint" "pyright" "pyupgrade" "revive" "statix" ];

  options.hookModule = lib.mkOption {
    type = types.deferredModule;
    internal = true;
    description = ''
      Base module that must be loaded into each hook.
    '';
  };

  config.hookModule = {
    imports = [ ./hook.nix ];
    config._module.args.default_stages = cfg.default_stages;
    config._module.args.default_language =
      if cfg.package.pname or "" == "pre-commit" && lib.versionAtLeast (cfg.package.version or "0") "4.4.0"
      then "unsupported"
      else "system";
  };
  config._module.args.hookModule = config.hookModule;

  # PLEASE keep this sorted alphabetically.
  options.settings = {
    rust = {
      check.cargoDeps = mkOption {
        type = types.nullOr types.attrs;
        description = "Cargo dependencies needed to run the checks.";
        example = "pkgs.rustPlatform.importCargoLock { lockFile = ./Cargo.lock; }";
        default = null;
      };
      cargoManifestPath = mkOption {
        type = types.nullOr types.str;
        description = "Path to Cargo.toml";
        default = null;
      };
    };
  };

  # PLEASE keep this sorted alphabetically.
  options.hooks =
    {
      alejandra = mkOption {
        description = "alejandra hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            check =
              mkOption {
                type = types.bool;
                description = "Check if the input is already formatted and disable writing in-place the modified content";
                default = false;
                example = true;
              };
            configPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "(experimental) Path to the alejandra.toml configuration file.";
                default = null;
              };
            exclude =
              mkOption {
                type = types.listOf types.str;
                description = "Files or directories to exclude from formatting.";
                default = [ ];
                example = [ "flake.nix" "./templates" ];
              };
            threads =
              mkOption {
                type = types.nullOr types.int;
                description = "Number of formatting threads to spawn.";
                default = null;
                example = 8;
              };
            verbosity =
              mkOption {
                type = types.enum [ "normal" "quiet" "silent" ];
                description = "Whether informational messages or all messages should be hidden or not.";
                default = "normal";
                example = "quiet";
              };
          };
        };
      };
      ansible-lint = mkOption {
        description = "ansible-lint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath = mkOption {
              type = types.str;
              description = "Path to the YAML configuration file.";
              # an empty string translates to use default configuration of the
              # underlying ansible-lint binary
              default = "";
            };
            subdir = mkOption {
              type = types.str;
              description = "Path to the Ansible subdirectory.";
              default = "";
            };
          };
        };
      };
      autoflake = mkOption {
        description = "autoflake hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "Path to autoflake binary.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.autoflake}/bin/autoflake"
                '';
              };

            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to autoflake.";
                default = "--in-place --expand-star-imports --remove-duplicate-keys --remove-unused-variables";
              };
          };
        };
      };
      biome = mkOption {
        description = "biome hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = ''
                  `biome` binary path.
                  For example, if you want to use the `biome` binary from `node_modules`, use `"./node_modules/.bin/biome"`.
                  Use a string instead of a path to avoid having to Git track the file in projects that use Nix flakes.
                '';
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.biome}/bin/biome"
                '';
                example = lib.literalExpression ''
                  "./node_modules/.bin/biome"
                '';
              };

            write =
              mkOption {
                type = types.bool;
                description = "Whether to edit files inplace.";
                default = true;
              };

            configPath = mkOption {
              type = types.str;
              description = "Path to the configuration JSON file";
              # an empty string translates to use default configuration of the
              # underlying biome binary (i.e biome.json if exists)
              default = "";
            };

            flags = mkOption {
              type = types.str;
              description = "Additional flags passed to biome. See all available [here](https://biomejs.dev/reference/cli/).";
              default = "";
              example = "--no-errors-on-unmatched";
            };
          };
        };
      };
      black = mkOption {
        description = "black hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags = mkOption {
              type = types.str;
              description = "Flags passed to black. See all available [here](https://black.readthedocs.io/en/stable/usage_and_configuration/the_basics.html#command-line-options).";
              default = "";
              example = "--skip-magic-trailing-comma";
            };
          };
        };
      };
      cabal2nix = mkOption {
        description = "cabal2nix hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            outputFilename =
              mkOption {
                type = types.str;
                description = "The name of the output file generated after running `cabal2nix`.";
                default = "default.nix";
              };
          };
        };
      };
      clippy = mkOption {
        description = "clippy hook";
        type = types.submodule
          ({ config, ... }: {
            imports = [ hookModule ];
            options.packageOverrides = {
              cargo = mkOption {
                type = types.package;
                description = "The cargo package to use";
              };
              clippy = mkOption {
                type = types.package;
                description = "The clippy package to use";
              };
            };
            options.settings = {
              denyWarnings = mkOption {
                type = types.bool;
                description = "Fail when warnings are present";
                default = false;
              };
              offline = mkOption {
                type = types.bool;
                description = "Run clippy offline";
                default = true;
              };
              allFeatures = mkOption {
                type = types.bool;
                description = "Run clippy with --all-features";
                default = false;
              };
              extraArgs = mkOption {
                type = types.str;
                description = "Additional arguments to pass to clippy";
                default = "";
              };
              allowedLints = mkOption {
                type = types.listOf types.str;
                description = "Lints to allow, passed to clippy as `-A <lint>`";
                default = [ ];
                example = [ "clippy::too_many_arguments" ];
              };
            };

            config.extraPackages = [
              config.packageOverrides.cargo
              config.packageOverrides.clippy
            ];
          });
      };
      cmake-format = mkOption {
        description = "cmake-format hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath = mkOption {
              type = types.str;
              description = "Path to the configuration file (.json,.python,.yaml)";
              default = "";
              example = ".cmake-format.json";
            };
            inPlace = mkOption {
              type = types.bool;
              description = "Format files in place (`--in-place`) instead of only checking formatting (`--check`).";
              default = false;
            };
          };
        };
      };
      convco = mkOption {
        description = "convco hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "Path to the configuration file (YAML or JSON)";
                default = null;
              };
          };
        };
      };
      credo = mkOption {
        description = "credo hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            strict =
              mkOption {
                type = types.bool;
                description = "Whether to auto-promote the changes.";
                default = true;
              };
          };
        };
      };
      deadnix = mkOption {
        description = "deadnix hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            edit =
              mkOption {
                type = types.bool;
                description = "Remove unused code and write to source file.";
                default = false;
              };

            exclude =
              mkOption {
                type = types.listOf types.str;
                description = "Files to exclude from analysis.";
                default = [ ];
              };

            hidden =
              mkOption {
                type = types.bool;
                description = "Recurse into hidden subdirectories and process hidden .*.nix files.";
                default = false;
              };

            noLambdaArg =
              mkOption {
                type = types.bool;
                description = "Don't check lambda parameter arguments.";
                default = false;
              };

            noLambdaPatternNames =
              mkOption {
                type = types.bool;
                description = "Don't check lambda pattern names (don't break nixpkgs `callPackage`).";
                default = false;
              };

            noUnderscore =
              mkOption {
                type = types.bool;
                description = "Don't check any bindings that start with a `_`.";
                default = false;
              };

            quiet =
              mkOption {
                type = types.bool;
                description = "Don't print a dead code report.";
                default = false;
              };
          };
        };
      };
      denofmt = mkOption {
        description = "denofmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            write =
              mkOption {
                type = types.bool;
                description = "Whether to edit files inplace.";
                default = true;
              };
            configPath =
              mkOption {
                type = types.str;
                description = "Path to the configuration JSON file";
                # an empty string translates to use default configuration of the
                # underlying deno binary (i.e deno.json or deno.jsonc)
                default = "";
              };
          };
        };
      };
      denolint = mkOption {
        description = "denolint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            format =
              mkOption {
                type = types.enum [ "default" "compact" "json" ];
                description = "Output format.";
                default = "default";
              };

            configPath =
              mkOption {
                type = types.str;
                description = "Path to the configuration JSON file";
                # an empty string translates to use default configuration of the
                # underlying deno binary (i.e deno.json or deno.jsonc)
                default = "";
              };
          };
        };
      };
      dune-fmt = mkOption {
        description = "dune-fmt hook";
        type = types.submodule
          ({ config, ... }: {
            imports = [ hookModule ];
            options.settings = {
              auto-promote =
                mkOption {
                  type = types.bool;
                  description = "Whether to auto-promote the changes.";
                  default = true;
                };

              extraRuntimeInputs =
                mkOption {
                  type = types.listOf types.package;
                  description = "Extra runtimeInputs to add to the environment, eg. `ocamlformat`.";
                  default = [ ];
                };
            };

            config.extraPackages = config.settings.extraRuntimeInputs;
          });
      };
      eclint = mkOption {
        description = "eclint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            fix =
              mkOption {
                type = types.bool;
                description = "Modify files in place rather than showing the errors.";
                default = false;
              };
            summary =
              mkOption {
                type = types.bool;
                description = "Only show number of errors per file.";
                default = false;
              };
            color =
              mkOption {
                type = types.enum [ "auto" "always" "never" ];
                description = "When to generate colored output.";
                default = "auto";
              };
            exclude =
              mkOption {
                type = types.listOf types.str;
                description = "Filter to exclude files.";
                default = [ ];
              };
            verbosity =
              mkOption {
                type = types.enum [ 0 1 2 3 4 ];
                description = "Log level verbosity";
                default = 0;
              };
          };
        };
      };
      eslint = mkOption {
        description = "eslint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = ''
                  `eslint` binary path.
                  For example, if you want to use the `eslint` binary from `node_modules`, use `"./node_modules/.bin/eslint"`.
                  Use a string instead of a path to avoid having to Git track the file in projects that use Nix flakes.
                '';
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.eslint}/bin/eslint"
                '';
                example = lib.literalExpression ''
                  "./node_modules/.bin/eslint"
                '';
              };

            extensions =
              mkOption {
                type = types.str;
                description =
                  "The pattern of files to run on, see [https://pre-commit.com/#hooks-files](https://pre-commit.com/#hooks-files).";
                default = "\\.js$";
              };
          };
        };
      };
      flake8 = mkOption {
        description = "flake8 hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "flake8 binary path. Should be used to specify flake8 binary from your Python environment.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.flake8}/bin/flake8"
                '';
              };
            extendIgnore =
              mkOption {
                type = types.listOf types.str;
                description = "List of additional ignore codes";
                default = [ ];
                example = [ "E501" ];
              };
            format =
              mkOption {
                type = types.str;
                description = "Output format.";
                default = "default";
              };
          };
        };
      };
      flynt = mkOption {
        description = "flynt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            aggressive =
              mkOption {
                type = types.bool;
                description = "Include conversions with potentially changed behavior.";
                default = false;
              };
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "flynt binary path. Can be used to specify the flynt binary from an existing Python environment.";
                default = null;
              };
            dry-run =
              mkOption {
                type = types.bool;
                description = "Do not change files in-place and print diff instead.";
                default = false;
              };
            exclude =
              mkOption {
                type = types.listOf types.str;
                description = "Ignore files with given strings in their absolute path.";
                default = [ ];
              };
            fail-on-change =
              mkOption {
                type = types.bool;
                description = "Fail when diff is not empty (for linting purposes).";
                default = true;
              };
            line-length =
              mkOption {
                type = types.nullOr types.int;
                description = "Convert expressions spanning multiple lines, only if the resulting single line will fit into this line length limit.";
                default = null;
              };
            no-multiline =
              mkOption {
                type = types.bool;
                description = "Convert only single line expressions.";
                default = false;
              };
            quiet =
              mkOption {
                type = types.bool;
                description = "Run without output.";
                default = false;
              };
            string =
              mkOption {
                type = types.bool;
                description = "Interpret the input as a Python code snippet and print the converted version.";
                default = false;
              };
            transform-concats =
              mkOption {
                type = types.bool;
                description = "Replace string concatenations with f-strings.";
                default = false;
              };
            verbose =
              mkOption {
                type = types.bool;
                description = "Run with verbose output.";
                default = false;
              };
          };
        };
      };
      fourmolu = mkOption {
        description = "fourmolu hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings.defaultExtensions = mkOption {
            type = types.listOf types.str;
            description = "Haskell language extensions to enable.";
            default = [ ];
          };
        };
      };
      golines = mkOption {
        description = "golines hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags = mkOption {
              type = types.str;
              description = "Flags passed to golines. See all available [here](https://github.com/segmentio/golines?tab=readme-ov-file#options)";
              default = "";
              example = "-m 120";
            };
          };
        };
      };
      google-java-format = mkOption {
        description = "google-java-format hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags = mkOption {
              type = types.str;
              description = "Additional flags passed to google-java-format. See all available [here](https://github.com/google/google-java-format/blob/master/README.md#usage).";
              default = "";
              example = "--aosp";
            };
          };
        };
      };
      gotest = mkOption {
        description = "gotest hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags = mkOption {
              type = types.str;
              description = "Flags passed to gotest. See all available [here](https://pkg.go.dev/cmd/go#hdr-Test_packages).";
              default = "";
              example = "-tags integration";
            };
          };
        };
      };
      headache = mkOption {
        description = "headache hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            header-file = mkOption {
              type = types.str;
              description = "Path to the header file.";
              default = ".header";
            };
          };
        };
      };
      hledger-fmt = mkOption {
        description = "hledger-fmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            fix =
              mkOption {
                type = types.bool;
                description = "Fix the files in place.";
                default = false;
              };
          };
        };
      };
      hlint = mkOption {
        description = "hlint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            hintFile =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "Path to hlint.yaml. By default, hlint searches for .hlint.yaml in the project root.";
                default = null;
              };
          };
        };
      };
      hpack = mkOption {
        description = "hpack hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            silent =
              mkOption {
                type = types.bool;
                description = "Whether generation should be silent.";
                default = false;
              };
          };
        };
      };
      isort = mkOption {
        description = "isort hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            profile =
              mkOption {
                type = types.enum [ "" "black" "django" "pycharm" "google" "open_stack" "plone" "attrs" "hug" "wemake" "appnexus" ];
                description = "Built-in profiles to allow easy interoperability with common projects and code styles.";
                default = "";
              };
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to isort. See all available [here](https://pycqa.github.io/isort/docs/configuration/options.html).";
                default = "";
              };
          };
        };
      };
      latexindent = mkOption {
        description = "latexindent hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to latexindent. See available flags [here](https://latexindentpl.readthedocs.io/en/latest/sec-how-to-use.html#from-the-command-line)";
                default = "--local --silent --overwriteIfDifferent";
              };
          };
        };
      };
      lacheck = mkOption {
        description = "lacheck hook";
        type = types.submodule {
          imports = [ hookModule ];
        };
      };
      lua-ls = mkOption {
        description = "lua-ls hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            checklevel = mkOption {
              type = types.enum [ "Error" "Warning" "Information" "Hint" ];
              description =
                "The diagnostic check level";
              default = "Warning";
            };
            configuration = mkOption {
              type = types.attrs;
              description =
                "See https://github.com/LuaLS/lua-language-server/wiki/Configuration-File#luarcjson";
              default = { };
            };
          };
        };
      };
      lychee = mkOption {
        description = "lychee hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath =
              mkOption {
                type = types.str;
                description = "Path to the config file.";
                default = "";
              };
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to lychee. See all available [here](https://lychee.cli.rs/#/usage/cli).";
                default = "";
              };
          };
        };
      };
      markdownlint = mkOption {
        description = "markdownlint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configuration =
              mkOption {
                type = types.attrs;
                description =
                  "See https://github.com/DavidAnson/markdownlint/blob/main/schema/.markdownlint.jsonc";
                default = { };
              };
          };
        };
      };
      markdownlint-cli2 = mkOption {
        description = "markdownlint-cli2 hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configuration =
              mkOption {
                type = types.attrs;
                description =
                  "Configuration options for markdownlint-cli2 (rules go under `config`, e.g. `{ config = { MD013 = false; }; ignores = [ ... ]; }`). See https://github.com/DavidAnson/markdownlint-cli2#configuration";
                default = { };
              };
            configPath =
              mkOption {
                type = types.str;
                description = "Path to the configuration file to use.";
                default = "";
              };
            configPointer =
              mkOption {
                type = types.str;
                description = "JSON Pointer to the configuration object within the configuration file.";
                default = "";
              };
            fix =
              mkOption {
                type = types.bool;
                description = "Automatically fix fixable issues.";
                default = false;
              };
            no-globs =
              mkOption {
                type = types.bool;
                description = "Ignore the 'globs' property if present in the configuration object.";
                default = false;
              };
            flags =
              mkOption {
                type = types.str;
                description = "Additional flags passed to markdownlint-cli2. See all available [here](https://github.com/DavidAnson/markdownlint-cli2#command-line).";
                default = "";
              };
          };
        };
      };
      mdl = mkOption {
        description = "mdl hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath =
              mkOption {
                type = types.str;
                description = "The configuration file to use.";
                default = "";
              };
            git-recurse =
              mkOption {
                type = types.bool;
                description = "Only process files known to git when given a directory.";
                default = false;
              };
            ignore-front-matter =
              mkOption {
                type = types.bool;
                description = "Ignore YAML front matter.";
                default = false;
              };
            json =
              mkOption {
                type = types.bool;
                description = "Format output as JSON.";
                default = false;
              };
            rules =
              mkOption {
                type = types.listOf types.str;
                description = "Markdown rules to use for linting. Per default all rules are processed.";
                default = [ ];
              };
            rulesets =
              mkOption {
                type = types.listOf types.str;
                description = "Specify additional ruleset files to load.";
                default = [ ];
              };
            show-aliases =
              mkOption {
                type = types.bool;
                description = "Show rule alias instead of rule ID when viewing rules.";
                default = false;
              };
            warnings =
              mkOption {
                type = types.bool;
                description = "Show Kramdown warnings.";
                default = false;
              };
            skip-default-ruleset =
              mkOption {
                type = types.bool;
                description = "Do not load the default markdownlint ruleset. Use this option if you only want to load custom rulesets.";
                default = false;
              };
            style =
              mkOption {
                type = types.str;
                description = "Select which style mdl uses.";
                default = "default";
              };
            tags =
              mkOption {
                type = types.listOf types.str;
                description = "Markdown rules to use for linting containing the given tags. Per default all rules are processed.";
                default = [ ];
              };
            verbose =
              mkOption {
                type = types.bool;
                description = "Increase verbosity.";
                default = false;
              };
          };
        };
      };
      mkdocs-linkcheck = mkOption {
        description = "mkdocs-linkcheck hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "mkdocs-linkcheck binary path. Should be used to specify the mkdocs-linkcheck binary from your Python environment.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.mkdocs-linkcheck}/bin/mkdocs-linkcheck"
                '';
              };

            path =
              mkOption {
                type = types.str;
                description = "Path to check";
                default = "";
              };

            local-only =
              mkOption {
                type = types.bool;
                description = "Whether to only check local links.";
                default = false;
              };

            recurse =
              mkOption {
                type = types.bool;
                description = "Whether to recurse directories under path.";
                default = false;
              };

            extension =
              mkOption {
                type = types.str;
                description = "File extension to scan for.";
                default = "";
              };

            method =
              mkOption {
                type = types.enum [ "get" "head" ];
                description = "HTTP method to use when checking external links.";
                default = "get";
              };
          };
        };
      };
      mypy = mkOption {
        description = "mypy hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "Mypy binary path. Should be used to specify the mypy executable in an environment containing your typing stubs.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.mypy}/bin/mypy"
                '';
              };
          };
        };
      };
      nbstripout = mkOption {
        description = "nbstripout hook";
        type = types.submodule {
          imports = [ hookModule ];
        };
      };
      nil = mkOption {
        description = "nil hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            denyWarnings = mkOption {
              type = types.bool;
              description = "Treat warnings like errors and exit with non-zero code";
              default = false;
            };
          };
        };
      };
      nixf-diagnose = mkOption {
        description = "nixf-diagnose hook";
        type = types.submodule {
          imports = [ hookModule ];
        };
      };
      nixfmt = mkOption {
        description = "nixfmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            width =
              mkOption {
                type = with types; nullOr int;
                description = "Maximum width in characters.";
                default = null;
              };
            indent =
              mkOption {
                type = with types; nullOr int;
                description = "Number of spaces to use for indentation.";
                default = null;
              };
          };
        };
      };
      no-commit-to-branch = mkOption {
        description = "no-commit-to-branch-hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            branch =
              mkOption {
                description = "Branches to disallow commits to.";
                type = types.listOf types.str;
                default = [ "main" ];
                example = [ "main" "master" ];
              };
            pattern =
              mkOption {
                description = "RegEx patterns for branch names to disallow commits to.";
                type = types.listOf types.str;
                default = [ ];
                example = [ "ma.*" ];
              };
          };
        };
      };
      nu-check = mkOption {
        description = "nu-check hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            asModule = mkEnableOption "parsing content as module";
          };
        };
      };
      nu-lint = mkOption {
        description = "nu-lint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath = mkOption {
              type = types.nullOr types.path;
              description = "Path to the nu-lint configuration file.";
              default = null;
            };
            fix = mkEnableOption "automatically fixing lint violations";
          };
        };
      };
      nufmt = mkOption {
        description = "nufmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath = mkOption {
              type = types.nullOr types.path;
              description = "Path to the nufmt.nuon configuration file.";
              default = null;
            };
          };
        };
      };
      ormolu = mkOption {
        description = "ormolu hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            defaultExtensions =
              mkOption {
                type = types.listOf types.str;
                description = "Haskell language extensions to enable.";
                default = [ ];
              };
            cabalDefaultExtensions =
              mkOption {
                type = types.bool;
                description = "Use `default-extensions` from `.cabal` files.";
                default = false;
              };
          };
        };
      };
      oxfmt = mkOption {
        description = "oxfmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = ''
                  `oxfmt` binary path.
                  For example, if you want to use the `oxfmt` binary from `node_modules`, use `"./node_modules/.bin/oxfmt"`.
                  Use a string instead of a path to avoid having to Git track the file in projects that use Nix flakes.
                '';
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.oxfmt}/bin/oxfmt"
                '';
                example = lib.literalExpression ''
                  "./node_modules/.bin/oxfmt"
                '';
              };

            mode =
              mkOption {
                type = types.enum [ "write" "check" "list-different" ];
                description = ''
                  Output mode.
                  * `write` - Format and write files in place (default).
                  * `check` - Check if files are formatted, also show statistics.
                  * `list-different` - List files that would be changed.
                '';
                default = "write";
              };

            threads =
              mkOption {
                type = types.nullOr types.int;
                description = "Number of threads to use. Set to 1 for using only 1 CPU core.";
                default = null;
              };

            configPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "Path to the configuration file.";
                default = null;
                example = "./oxfmtrc.json";
              };
          };
        };
      };
      oxlint = mkOption {
        description = "oxlint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            allow =
              mkOption {
                type = types.listOf types.str;
                description = "Allow the rule or category (suppress the lint).";
                default = [ ];
                example = [ "correctness" "no-debugger" ];
              };

            warn =
              mkOption {
                type = types.listOf types.str;
                description = "Warn on the rule or category (emit a warning).";
                default = [ ];
                example = [ "suspicious" ];
              };

            deny =
              mkOption {
                type = types.listOf types.str;
                description = "Deny the rule or category (emit an error).";
                default = [ ];
                example = [ "correctness" "perf" ];
              };

            plugins =
              mkOption {
                type = types.listOf (types.enum [ "import" "jest" "jsdoc" "jsx-a11y" "nextjs" "node" "oxc" "promise" "react" "react-perf" "typescript" "unicorn" "vitest" "vue" ]);
                description = "Plugins to enable. Plugins not in this list will be disabled.";
                default = [ "oxc" "unicorn" "typescript" ];
              };

            binPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = ''
                  `oxlint` binary path.
                  For example, if you want to use the `oxlint` binary from `node_modules`, use `"./node_modules/.bin/oxlint"`.
                  Use a string instead of a path to avoid having to Git track the file in projects that use Nix flakes.
                '';
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.oxlint}/bin/oxlint"
                '';
                example = lib.literalExpression ''
                  "./node_modules/.bin/oxlint"
                '';
              };

            fix =
              mkOption {
                type = types.listOf (types.enum [ "safe" "suggestions" "dangerously" ]);
                description = ''
                  Which fix tiers to enable. Each tier is independent and combinable.
                  * `safe` - Fix as many issues as possible (`--fix`).
                  * `suggestions` - Apply auto-fixable suggestions that may change program behavior (`--fix-suggestions`).
                  * `dangerously` - Apply dangerous fixes and suggestions (`--fix-dangerously`).
                '';
                default = [ ];
                example = [ "safe" "suggestions" ];
              };

            denyWarnings =
              mkOption {
                type = types.bool;
                description = "Ensure warnings produce a non-zero exit code.";
                default = false;
              };

            format =
              mkOption {
                type = types.enum [ "default" "checkstyle" "github" "gitlab" "json" "junit" "stylish" "unix" ];
                description = "Output format.";
                default = "default";
              };

            quiet =
              mkOption {
                type = types.bool;
                description = "Disable reporting on warnings, only errors are reported.";
                default = false;
              };

            maxWarnings =
              mkOption {
                type = types.nullOr types.int;
                description = "Specify a warning threshold, which can be used to force exit with an error status if there are too many warning-level rule violations.";
                default = null;
              };

            silent =
              mkOption {
                type = types.bool;
                description = "Do not display any diagnostics.";
                default = false;
              };

            typeAware =
              mkOption {
                type = types.bool;
                description = "Enable rules that require type information.";
                default = false;
              };

            typeCheck =
              mkOption {
                type = types.bool;
                description = "Enable experimental type checking (includes TypeScript compiler diagnostics).";
                default = false;
              };

            disableNestedConfig =
              mkOption {
                type = types.bool;
                description = "Disable the automatic loading of nested configuration files.";
                default = false;
              };

            ignorePath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "Specify the file to use as your ignore file.";
                default = null;
                example = "./.eslintignore";
              };

            ignorePattern =
              mkOption {
                type = types.listOf types.str;
                description = "Patterns of files to ignore (in addition to those in ignore files).";
                default = [ ];
                example = [ "*.test.js" "dist/" ];
              };

            noIgnore =
              mkOption {
                type = types.bool;
                description = "Disable excluding files from ignore files and ignore patterns.";
                default = false;
              };

            threads =
              mkOption {
                type = types.nullOr types.int;
                description = "Number of threads to use. Set to 1 for using only 1 CPU core.";
                default = null;
              };

            reportUnusedDisableDirectivesSeverity =
              mkOption {
                type = types.nullOr (types.enum [ "error" "warn" "log" "debug" ]);
                description = "Severity level for unused disable directives.";
                default = null;
              };

            tsconfig =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "TypeScript tsconfig.json path for reading path alias and project references.";
                default = null;
                example = "./tsconfig.json";
              };

            configPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = "Path to the configuration file.";
                default = null;
                example = "./oxlintrc.json";
              };
          };
        };
      };
      php-cs-fixer = mkOption {
        description = "php-cs-fixer hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "PHP-CS-Fixer binary path.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.php-cs-fixer}/bin/php-cs-fixer"
                '';
              };
          };
        };
      };
      phpcbf = mkOption {
        description = "phpcbf hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "PHP_CodeSniffer binary path.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.phpcbf}/bin/phpcbf"
                '';
              };
          };
        };
      };
      phpcs = mkOption {
        description = "phpcs hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "PHP_CodeSniffer binary path.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.phpcs}/bin/phpcs"
                '';
              };
          };
        };
      };
      phpstan = mkOption {
        description = "phpstan hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "PHPStan binary path.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.phpstan}/bin/phpstan"
                '';
              };
          };
        };
      };
      # See all CLI flags for prettier [here](https://prettier.io/docs/en/cli.html).
      # See all options for prettier [here](https://prettier.io/docs/en/options.html).
      prettier = mkOption {
        description = "prettier hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                description = ''
                  `prettier` binary path.
                  For example, if you want to use the `prettier` binary from `node_modules`, use `"./node_modules/.bin/prettier"`.
                  Use a string instead of a path to avoid having to Git track the file in projects that use Nix flakes.
                '';
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.prettier}/bin/prettier"
                '';
                example = lib.literalExpression ''
                  "./node_modules/.bin/prettier"
                '';
              };
            allow-parens =
              mkOption {
                description = "Include parentheses around a sole arrow function parameter.";
                default = "always";
                type = types.enum [ "always" "avoid" ];
              };
            bracket-same-line =
              mkOption {
                description = "Put > of opening tags on the last line instead of on a new line.";
                type = types.bool;
                default = false;
              };
            cache =
              mkOption {
                description = "Only format changed files.";
                type = types.bool;
                default = false;
              };
            cache-location =
              mkOption {
                description = "Path to the cache file location used by `--cache` flag.";
                type = types.str;
                default = "./node_modules/.cache/prettier/.prettier-cache";
              };
            cache-strategy =
              mkOption {
                description = "Strategy for the cache to use for detecting changed files.";
                type = types.nullOr (types.enum [ "metadata" "content" ]);
                default = null;
              };
            check =
              mkOption {
                description = "Output a human-friendly message and a list of unformatted files, if any.";
                type = types.bool;
                default = false;
              };
            list-different =
              mkOption {
                description = "Print the filenames of files that are different from Prettier formatting.";
                type = types.bool;
                default = true;
              };
            color =
              mkOption {
                description = "Colorize error messages.";
                type = types.bool;
                default = true;
              };
            configPath =
              mkOption {
                description = "Path to a Prettier configuration file (.prettierrc, package.json, prettier.config.js).";
                type = types.str;
                default = "";
              };
            config-precedence =
              mkOption {
                description = "Defines how config file should be evaluated in combination of CLI options.";
                type = types.enum [ "cli-override" "file-override" "prefer-file" ];
                default = "cli-override";
              };
            embedded-language-formatting =
              mkOption {
                description = "Control how Prettier formats quoted code embedded in the file.";
                type = types.enum [ "auto" "off" ];
                default = "auto";
              };
            end-of-line =
              mkOption {
                description = "Which end of line characters to apply.";
                type = types.enum [ "lf" "crlf" "cr" "auto" ];
                default = "lf";
              };
            html-whitespace-sensitivity =
              mkOption {
                description = "How to handle whitespaces in HTML.";
                type = types.enum [ "css" "strict" "ignore" ];
                default = "css";
              };
            ignore-path =
              mkOption {
                description = "Path to a file containing patterns that describe files to ignore.
                By default, prettier looks for `./.gitignore` and `./.prettierignore`.
                Multiple values are accepted.";
                type = types.listOf (types.oneOf [ types.str types.path ]);
                default = [ ];
              };
            ignore-unknown =
              mkOption {
                description = "Ignore unknown files.";
                type = types.bool;
                default = true;
              };
            insert-pragma =
              mkOption {
                description = "Insert @format pragma into file's first docblock comment.";
                type = types.bool;
                default = false;
              };
            jsx-single-quote =
              mkOption {
                description = "Use single quotes in JSX.";
                type = types.bool;
                default = false;
              };
            log-level =
              mkOption {
                description = "What level of logs to report.";
                type = types.enum [ "silent" "error" "warn" "log" "debug" ];
                default = "log";
                example = "debug";
              };
            no-bracket-spacing =
              mkOption {
                description = "Do not print spaces between brackets.";
                type = types.bool;
                default = false;
              };
            no-config =
              mkOption {
                description = "Do not look for a configuration file.";
                type = types.bool;
                default = false;
              };
            no-editorconfig =
              mkOption {
                description = "Don't take .editorconfig into account when parsing configuration.";
                type = types.bool;
                default = false;
              };
            no-error-on-unmatched-pattern =
              mkOption {
                description = "Prevent errors when pattern is unmatched.";
                type = types.bool;
                default = false;
              };
            no-semi =
              mkOption {
                description = "Do not print semicolons, except at the beginning of lines which may need them.";
                type = types.bool;
                default = false;
              };
            parser =
              mkOption {
                description = "Which parser to use.";
                type = types.enum [ "" "flow" "babel" "babel-flow" "babel-ts" "typescript" "acorn" "espree" "meriyah" "css" "less" "scss" "json" "json5" "json-stringify" "graphql" "markdown" "mdx" "vue" "yaml" "glimmer" "html" "angular" "lwc" ];
                default = "";
              };
            print-width =
              mkOption {
                type = types.int;
                description = "Line length that the printer will wrap on.";
                default = 80;
              };
            prose-wrap =
              mkOption {
                description = "When to or if at all hard wrap prose to print width.";
                type = types.enum [ "always" "never" "preserve" ];
                default = "preserve";
              };
            plugins =
              mkOption {
                description = "Add plugins from paths.";
                type = types.listOf types.str;
                default = [ ];
              };
            quote-props =
              mkOption {
                description = "Change when properties in objects are quoted.";
                type = types.enum [ "as-needed" "consistent" "preserve" ];
                default = "as-needed";
              };
            require-pragma =
              mkOption {
                description = "Require either '@prettier' or '@format' to be present in the file's first docblock comment.";
                type = types.bool;
                default = false;
              };
            single-attribute-per-line =
              mkOption {
                description = "Enforce single attribute per line in HTML, Vue andJSX.";
                type = types.bool;
                default = false;
              };
            single-quote =
              mkOption {
                description = "Number of spaces per indentation-level.";
                type = types.bool;
                default = false;
              };
            tab-width =
              mkOption {
                description = "Line length that the printer will wrap on.";
                type = types.int;
                default = 2;
              };
            trailing-comma =
              mkOption {
                description = "Print trailing commas wherever possible in multi-line comma-separated syntactic structures.";
                type = types.enum [ "all" "es5" "none" ];
                default = "all";
              };
            use-tabs =
              mkOption {
                type = types.bool;
                description = "Indent with tabs instead of spaces.";
                default = false;
              };
            vue-indent-script-and-style =
              mkOption {
                description = "Indent script and style tags in Vue files.";
                type = types.bool;
                default = false;
              };
            with-node-modules =
              mkOption {
                type = types.bool;
                description = "Process files inside 'node_modules' directory.";
                default = false;
              };
            write =
              mkOption {
                description = "Edit files in-place.";
                type = types.bool;
                default = true;
              };
          };
        };
      };
      pretty-format-json = mkOption
        {
          description = "pretty-format-json hook";
          type = types.submodule {
            imports = [ hookModule ];
            options.settings = {
              autofix =
                mkOption {
                  type = types.bool;
                  description = "Automatically format JSON files.";
                  default = false;
                };
              indent =
                mkOption {
                  type = types.nullOr (types.oneOf [ types.int types.str ]);
                  description = "Control the indentation (either a number for a number of spaces or a string of whitespace). Defaults to 2 spaces.";
                  default = null;
                };
              no-ensure-ascii =
                mkOption {
                  type = types.bool;
                  description = "Preserve unicode characters instead of converting to escape sequences.";
                  default = false;
                };
              no-sort-keys =
                mkOption {
                  type = types.bool;
                  description = "When autofixing, retain the original key ordering (instead of sorting the keys).";
                  default = false;
                };
              top-keys =
                mkOption {
                  type = types.listOf types.str;
                  description = "Keys to keep at the top of mappings.";
                  default = [ ];
                };
            };
          };
        };
      proselint = mkOption {
        description = "proselint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            config =
              mkOption {
                type = types.str;
                description = "Multiline-string configuration passed as config file.";
                default = "";
                example = ''
                  {
                    "checks": {
                      "typography.diacritical_marks": false
                    }
                  }
                '';
              };
            configPath =
              mkOption {
                type = types.str;
                description = "Path to the config file.";
                default = "";
              };
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to proselint.";
                default = "";
              };
          };
        };
      };
      promtool-rules = mkOption {
        description = "promtool-rules hook";
        type = types.submodule {
          imports = [ hookModule ];
        };
      };
      psalm = mkOption {
        description = "psalm hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "Psalm binary path.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.psalm}/bin/psalm"
                '';
              };
          };
        };
      };
      pylint = mkOption {
        description = "pylint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "Pylint binary path. Should be used to specify Pylint binary from your Python environment.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.pylint}/bin/pylint"
                '';
              };
            reports =
              mkOption {
                type = types.bool;
                description = "Whether to display a full report.";
                default = false;
              };
            score =
              mkOption {
                type = types.bool;
                description = "Whether to activate the evaluation score.";
                default = true;
              };
          };
        };
      };
      pyright = mkOption {
        description = "pyright hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "Pyright binary path. Should be used to specify the pyright executable in an environment containing your typing stubs.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.pyright}/bin/pyright"
                '';
              };
          };
        };
      };
      pyupgrade = mkOption {
        description = "pyupgrade hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "pyupgrade binary path. Should be used to specify the pyupgrade binary from your Python environment.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.pyupgrade}/bin/pyupgrade"
                '';
              };
          };
        };
      };
      regal = mkOption {
        description = "regal hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags = mkOption {
              type = types.str;
              description = "Flags passed to regal. For available options run 'regal lint --help'";
              default = "";
              example = "--disable-category style";
            };
          };
        };
      };
      reuse = mkOption {
        description = "reuse hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            flags = mkOption {
              type = types.str;
              description = "Flags passed to reuse. For available options run 'reuse lint --help'";
              default = "";
              example = "--json";
            };
          };
        };
      };
      revive = mkOption {
        description = "revive hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath =
              mkOption {
                type = types.str;
                description = "Path to the configuration TOML file.";
                # an empty string translates to use default configuration of the
                # underlying revive binary
                default = "";
              };
          };
        };
      };
      ripsecrets = mkOption {
        description = "ripsecrets hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            additionalPatterns =
              mkOption {
                type = types.listOf types.str;
                description = "Additional regex patterns used to find secrets. If there is a matching group in the regex the matched group will be tested for randomness before being reported as a secret.";
                default = [ ];
              };
          };
        };
      };
      rome = mkOption {
        description = "Deprecated rome hook. Use biome instead.";
        visible = false;
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr (types.oneOf [ types.str types.path ]);
                description = ''
                  `rome` binary path.
                  For example, if you want to use the `rome` binary from `node_modules`, use `"./node_modules/.bin/rome"`.
                  Use a string instead of a path to avoid having to Git track the file in projects that use Nix flakes.
                '';
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.rome}/bin/rome
                '';
                example = lib.literalExpression ''
                  "./node_modules/.bin/rome"
                '';
              };

            write =
              mkOption {
                type = types.bool;
                description = "Whether to edit files inplace.";
                default = true;
              };

            configPath = mkOption {
              type = types.str;
              description = "Path to the configuration JSON file";
              # an empty string translates to use default configuration of the
              # underlying biome binary (i.e biome.json if exists)
              default = "";
            };
          };
        };
      };
      rumdl = mkOption {
        description = "rumdl hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configuration =
              mkOption {
                type = types.attrs;
                description =
                  "See https://github.com/rvben/rumdl?tab=readme-ov-file#configuration";
                default = { };
                example = {
                  configuration = {
                    MD013 = {
                      line-length = 100;
                    };
                  };
                };
              };
          };
        };
      };
      rustfmt = mkOption {
        description = ''
          Additional rustfmt settings

          Override the `rustfmt` and `cargo` packages by setting `hooks.rustfmt.packageOverrides`.

          ```
          hooks.rustfmt.packageOverrides.cargo = pkgs.cargo;
          hooks.rustfmt.packageOverrides.rustfmt = pkgs.rustfmt;
          ```
        '';
        type = types.submodule ({ config, ... }: {
          imports = [ hookModule ];
          options = {
            packageOverrides = {
              cargo = mkOption {
                type = types.package;
                description = "The cargo package to use.";
              };
              rustfmt = mkOption {
                type = types.package;
                description = "The rustfmt package to use.";
              };
            };
            settings =
              let
                nameType = types.strMatching "[][*?!0-9A-Za-z_-]+";
              in
              {
                all = mkOption {
                  type = types.bool;
                  description = "Format all packages, and also their local path-based dependencies";
                  default = true;
                };
                check = mkOption {
                  type = types.bool;
                  description = "Run rustfmt in check mode";
                  default = false;
                };
                color = mkOption {
                  type = types.enum [ "auto" "always" "never" ];
                  description = "Coloring the output";
                  default = "always";
                };
                config = mkOption {
                  type = types.attrs;
                  description = "Override configuration values";
                  default = { };
                  apply = config:
                    let
                      config' = lib.mapAttrsToList
                        (key: value: "${key}=${toString value}")
                        config;
                    in
                    if config != { }
                    then
                      (builtins.concatStringsSep "," config')
                    else
                      null;
                };
                config-path = mkOption {
                  type = types.nullOr types.str;
                  description = "Path to rustfmt.toml config file";
                  default = null;
                };
                emit = mkOption {
                  type = types.nullOr (types.enum [ "files" "stdout" ]);
                  description = "What data to emit and how";
                  default = null;
                };
                files-with-diff = mkOption {
                  type = types.bool;
                  description = "";
                  default = hooks.rustfmt.settings.message-format == "short";
                };
                manifest-path = mkOption {
                  type = types.nullOr types.str;
                  description = "Path to Cargo.toml";
                  default = settings.rust.cargoManifestPath;
                };
                message-format = mkOption {
                  type = types.nullOr (types.enum [ "human" "short" ]);
                  description = "The output format of diagnostic messages";
                  default = null;
                };
                package = mkOption {
                  type = types.listOf nameType;
                  description = "Package(s) to check";
                  default = [ ];
                };
                verbose = mkOption {
                  type = types.bool;
                  description = "Use verbose output";
                  default = false;
                };
              };
          };
          config.extraPackages = [
            config.packageOverrides.cargo
            config.packageOverrides.rustfmt
          ];
        });
      };
      shfmt = mkOption {
        description = "shfmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            language-dialect = mkOption {
              type = types.nullOr (types.enum [ "auto" "bash" "posix" "mksh" "bats" ]);
              description = "Shell language dialect.";
              default = "auto";
            };
            simplify = mkOption {
              type = types.bool;
              description = "Simplify the code.";
              default = true;
            };
            indent = mkOption {
              type = types.nullOr (types.oneOf [ types.int types.str ]);
              description = "0 for tabs, >0 for number of spaces.";
              default = null;
            };
            binary-next-line = mkOption {
              type = types.bool;
              description = "Binary ops like && and | may start a line.";
              default = false;
            };
            case-indent = mkOption {
              type = types.bool;
              description = "Switch cases will be indented.";
              default = false;
            };
            space-redirects = mkOption {
              type = types.bool;
              description = "Redirect operators will be followed by a space.";
              default = false;
            };
            keep-padding = mkOption {
              type = types.bool;
              description = "Keep column alignment paddings.";
              default = false;
            };
            func-next-line = mkOption {
              type = types.bool;
              description = "Function opening braces are placed on a separate line.";
              default = false;
            };
          };
        };
      };
      sqlfluff = lib.mkOption {
        description = "sqlfluff hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath = mkOption {
              type = types.nullOr (types.oneOf [ types.str types.path ]);
              description = "Path to the SQLFluff config file.";
              default = null;
              example = ".sqlfluff";
            };
            dialect = mkOption {
              type = types.nullOr types.str;
              description = "SQL dialect to use (e.g. postgres, mysql, ansi).";
              default = null;
              example = "postgres";
            };
            path = mkOption {
              type = types.nullOr (types.oneOf [ types.str types.path ]);
              description = "Path to lint. If null, sqlfluff will lint the files passed by the hook runner.";
              default = null;
              example = "migrations/";
            };
            excludeRules = mkOption {
              type = types.listOf types.str;
              description = "Exclude specific rules from linting. For example, [\"LT01\", \"LT02\"].";
              default = [ ];
              example = [ "LT01" "LT02" ];
            };
            ignoreLocalConfig = mkOption {
              type = types.bool;
              description = "Ignore config files in default search path locations. Useful when combined with `configPath` to only use the specified config file.";
              default = false;
            };
            rules = mkOption {
              type = types.listOf types.str;
              description = "Narrow linting to specific rules. For example, [\"LT01\", \"LT02\"].";
              default = [ ];
              example = [ "LT01" "LT02" ];
            };
            processes = mkOption {
              type = types.nullOr types.int;
              description = "The number of parallel processes to run.";
              default = null;
              example = 4;
            };
            format = mkOption {
              type = types.enum [ "human" "json" "yaml" "sarif" "github-annotation" "github-annotation-native" "none" ];
              description = "The format to return lint results in.";
              default = "human";
            };
          };
        };
      };
      statix = mkOption {
        description = "statix hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            config =
              mkOption {
                type = types.nullOr types.str;
                description = "Path to statix.toml or its parent directory.";
                default = null;
              };

            format =
              mkOption {
                type = types.enum [ "stderr" "errfmt" "json" ];
                description = "Error Output format.";
                default = "errfmt";
              };

            ignore =
              mkOption {
                type = types.nullOr (types.listOf types.str);
                description = "Globs of file patterns to skip.";
                default = null;
                example = [ "flake.nix" "_*" ];
              };

            unrestricted =
              mkOption {
                type = types.bool;
                description = "Don't respect .gitignore files.";
                default = false;
                example = true;
              };
          };
        };
      };
      stylua = mkOption {
        description = "stylua hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            syntax =
              mkOption {
                type = types.nullOr (types.enum [ "All" "Lua51" "Lua52" "Lua53" "Lua54" "LuaJIT" "Luau" "CfxLua" ]);
                description = "Disambiguation for the style of Lua syntax being formatted.";
                default = null;
                example = "Lua53";
              };
            column_width =
              mkOption {
                type = types.nullOr types.int;
                description = "Approximate line length for printing. Used as a guide for line wrapping, not a hard requirement.";
                default = null;
                example = 120;
              };
            line_endings =
              mkOption {
                type = types.nullOr (types.enum [ "Unix" "Windows" ]);
                description = "Line endings type.";
                default = null;
                example = "Unix";
              };
            indent_type =
              mkOption {
                type = types.nullOr (types.enum [ "Tabs" "Spaces" ]);
                description = "Indent type.";
                default = null;
                example = "Tabs";
              };
            indent_width =
              mkOption {
                type = types.nullOr types.int;
                description = "Character size of a single indentation. With `Tabs`, used only as a heuristic for column width.";
                default = null;
                example = 4;
              };
            quote_style =
              mkOption {
                type = types.nullOr (types.enum [ "AutoPreferDouble" "AutoPreferSingle" "ForceDouble" "ForceSingle" ]);
                description = "Quote style for string literals.";
                default = null;
                example = "AutoPreferDouble";
              };
            call_parentheses =
              mkOption {
                type = types.nullOr (types.enum [ "Always" "NoSingleString" "NoSingleTable" "None" "Input" ]);
                description = "Whether parentheses are applied on function calls with a single string or table argument.";
                default = null;
                example = "Always";
              };
            space_after_function_names =
              mkOption {
                type = types.nullOr (types.enum [ "Never" "Definitions" "Calls" "Always" ]);
                description = "Whether to add a space between the function name and the parentheses.";
                default = null;
                example = "Never";
              };
            block_newline_gaps =
              mkOption {
                type = types.nullOr (types.enum [ "Never" "Preserve" ]);
                description = "Whether to preserve leading and trailing newline gaps for blocks.";
                default = null;
                example = "Never";
              };
            collapse_simple_statement =
              mkOption {
                type = types.nullOr (types.enum [ "Never" "Input" "FunctionOnly" "ConditionalOnly" "Always" ]);
                description = "Whether to collapse simple statements.";
                default = null;
                example = "Never";
              };
            sort_requires.enabled =
              mkOption {
                type = types.nullOr types.bool;
                description = "Whether to sort consecutive `require` statements within each block.";
                default = null;
                example = true;
              };
          };
        };
      };
      sort-file-contents = mkOption {
        description = "sort-file-contents-hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            ignore-case =
              mkOption {
                type = types.bool;
                description = "Fold lower case to upper case characters.";
                default = false;
              };
            unique =
              mkOption {
                type = types.bool;
                description = "Ensure each line is unique.";
                default = false;
              };
          };
        };
      };
      treefmt = mkOption {
        description = ''
          Treefmt hook.

          Include any additional formatters configured by treefmt as `hooks.treefmt.settings.formatters`.

          ```
          hooks.treefmt.settings.formatters = [
            pkgs.nixpkgs-fmt
            pkgs.black
          ];
          ```

          Override `treefmt` itself by setting `hooks.treefmt.packageOverrides.treefmt`.

          ```
          hooks.treefmt.packageOverrides.treefmt = pkgs.treefmt;
          ```
        '';
        type = types.submodule
          ({ config, ... }:
            {
              imports = [ hookModule ];
              options.packageOverrides = {
                treefmt = mkOption {
                  type = types.package;
                  description = "The treefmt package to use";
                };
              };
              options.settings = {
                fail-on-change =
                  mkOption {
                    type = types.bool;
                    description = "Fail if some files require re-formatting.";
                    default = true;
                  };
                no-cache =
                  mkOption {
                    type = types.bool;
                    description = "Ignore the evaluation cache entirely.";
                    default = true;
                  };
                formatters = mkOption {
                  type = types.listOf types.package;
                  description = "The formatter packages configured by treefmt";
                  default = [ ];
                };
              };

              config.extraPackages = config.settings.formatters;
            });
      };
      ty = mkOption {
        description = "ty hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binPath =
              mkOption {
                type = types.nullOr types.str;
                description = "`ty` binary path. Should be used to specify the ty binary from your Python environment.";
                default = null;
                defaultText = lib.literalExpression ''
                  "''${tools.ty}/bin/ty"
                '';
              };
            fix =
              mkOption {
                type = types.bool;
                description = "Apply fixes to resolve errors.";
                default = false;
              };
            addIgnore =
              mkOption {
                type = types.bool;
                description = "Adds `ty: ignore` comments to suppress all rule diagnostics.";
                default = false;
              };
            error =
              mkOption {
                type = types.listOf types.str;
                description = "Treat the given rule as having severity 'error'. Use 'all' to apply to all rules.";
                default = [ ];
                example = [ "possibly-unresolved-reference" ];
              };
            warn =
              mkOption {
                type = types.listOf types.str;
                description = "Treat the given rule as having severity 'warn'. Use 'all' to apply to all rules.";
                default = [ ];
                example = [ "division-by-zero" ];
              };
            ignore =
              mkOption {
                type = types.listOf types.str;
                description = "Disables the rule. Use 'all' to apply to all rules.";
                default = [ ];
                example = [ "unused-ignore-comment" ];
              };
            errorOnWarning =
              mkOption {
                type = types.bool;
                description = "Use exit code 1 if there are any warning-level diagnostics.";
                default = false;
              };
            exitZero =
              mkOption {
                type = types.bool;
                description = "Always use exit code 0, even when there are error-level diagnostics.";
                default = false;
              };
            project =
              mkOption {
                type = types.nullOr types.str;
                description = "Run the command within the given project directory.";
                default = null;
              };
            python =
              mkOption {
                type = types.nullOr types.str;
                description = "Path to your project's Python environment or interpreter.";
                default = null;
              };
            pythonVersion =
              mkOption {
                type = types.nullOr types.str;
                description = "Python version to assume when resolving types.";
                default = null;
                example = "3.12";
              };
            pythonPlatform =
              mkOption {
                type = types.nullOr types.str;
                description = "Target platform to assume when resolving types.";
                default = null;
                example = "linux";
              };
            typeshed =
              mkOption {
                type = types.nullOr types.str;
                description = "Custom directory to use for stdlib typeshed stubs.";
                default = null;
              };
            extraSearchPath =
              mkOption {
                type = types.listOf types.str;
                description = "Additional path to use as a module-resolution source.";
                default = [ ];
              };
            exclude =
              mkOption {
                type = types.listOf types.str;
                description = "Glob patterns for files to exclude from type checking.";
                default = [ ];
                example = [ "tests/" "**/__pycache__/**" ];
              };
            respectIgnoreFiles =
              mkOption {
                type = types.nullOr types.bool;
                description = "Respect file exclusions via `.gitignore` and other standard ignore files. Use `--no-respect-ignore-files` to disable.";
                default = null;
              };
            forceExclude =
              mkOption {
                type = types.nullOr types.bool;
                description = "Enforce exclusions, even for paths passed to ty directly on the command-line. Use `--no-force-exclude` to disable.";
                default = null;
              };
            outputFormat =
              mkOption {
                type = types.nullOr (types.enum [ "full" "concise" "gitlab" "github" "junit" ]);
                description = "The format to use for printing diagnostic messages.";
                default = null;
              };
            color =
              mkOption {
                type = types.nullOr (types.enum [ "auto" "always" "never" ]);
                description = "Control when colored output is used.";
                default = null;
              };
            noProgress =
              mkOption {
                type = types.bool;
                description = "Hide all progress outputs.";
                default = false;
              };
            verbosity =
              mkOption {
                type = types.enum [ "silent" "quiet" "default" "verbose" "more-verbose" "most-verbose" ];
                description = "Output verbosity: `silent` (`-qq`), `quiet` (`-q`), `default`, `verbose` (`-v`), `more-verbose` (`-vv`), or `most-verbose` (`-vvv`).";
                default = "default";
              };
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to ty. For available options run 'ty check --help'.";
                default = "";
                example = "-c terminal.error-on-warning=true";
              };
            configFile =
              mkOption {
                type = types.nullOr types.str;
                description = "The path to a `ty.toml` file to use for configuration.";
                default = null;
              };
          };
        };
      };
      typos = mkOption {
        description = "typos hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            binary =
              mkOption {
                type = types.bool;
                description = "Whether to search binary files.";
                default = false;
              };

            color =
              mkOption {
                type = types.enum [ "auto" "always" "never" ];
                description = "When to use generate output.";
                default = "auto";
              };

            config =
              mkOption {
                type = toml.type;
                description = "Configuration as in https://github.com/crate-ci/typos/blob/master/docs/reference.md.";
                default = { };
                example = {
                  files.ignore-dot = true;
                  default.binary = false;
                  type.py.extend-glob = [ ];
                };
              };

            configPath =
              mkOption {
                type = types.str;
                description = "Path to a custom config file. Ignored if `typos.settings.config` is set.";
                default = "";
                example = ".typos.toml";
              };

            diff =
              mkOption {
                type = types.bool;
                description = "Print a diff of what would change.";
                default = false;
              };

            exclude =
              mkOption {
                type = with types; coercedTo str (s: [ s ]) (listOf str);
                description = "Ignore files and directories matching one of the globs.";
                default = [ ];
                example = [ "*.nix" ];
              };

            force-exclude =
              mkOption {
                type = types.bool;
                description = "Respect excluded files even for paths passed explicitly.";
                default = true;
                example = false;
              };

            format =
              mkOption {
                type = types.enum [ "silent" "brief" "long" "json" ];
                description = "Output format to use.";
                default = "long";
              };

            hidden =
              mkOption {
                type = types.bool;
                description = "Search hidden files and directories.";
                default = false;
              };

            ignored-words =
              mkOption {
                type = types.listOf types.str;
                description = "Spellings and words to ignore.";
                default = [ ];
                example = [
                  "MQTT"
                  "mosquitto"
                ];
              };

            locale =
              mkOption {
                type = types.enum [ "en" "en-us" "en-gb" "en-ca" "en-au" ];
                description = "Which language to use for spell checking.";
                default = "en";
              };

            no-check-filenames =
              mkOption {
                type = types.bool;
                description = "Skip verifying spelling in file names.";
                default = false;
              };

            no-check-files =
              mkOption {
                type = types.bool;
                description = "Skip verifying spelling in files.";
                default = false;
              };

            no-unicode =
              mkOption {
                type = types.bool;
                description = "Only allow ASCII characters in identifiers.";
                default = false;
              };

            quiet =
              mkOption {
                type = types.bool;
                description = "Less output per occurrence.";
                default = false;
              };

            verbose =
              mkOption {
                type = types.bool;
                description = "More output per occurrence.";
                default = false;
              };

            write =
              mkOption {
                type = types.bool;
                description = "Fix spelling in files by writing them. Cannot be used with `typos.settings.diff`.";
                default = false;
              };
          };
        };
      };
      uv-export = mkOption {
        description = "uv export hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            format =
              mkOption {
                type = types.enum [ "requirements.txt" "pylock.toml" ];
                description = "Output format of the project's lockfile.";
                # Most useful for compliance with PEP 751
                default = "pylock.toml";
                example = "requirements.txt";
              };
            locked =
              mkOption {
                type = types.bool;
                description = ''
                  Assert that the `uv.lock` will remain unchanged.
                  Requires that the lockfile is up-to-date. If the lockfile is missing or needs to be updated, uv will exit with an error.
                '';
                default = true;
              };
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to `uv export`";
                default = "";
              };
          };
        };
      };
      vale = mkOption {
        description = "vale hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configuration =
              mkOption {
                type = types.str;
                description = "Multiline-string configuration passed as config file.";
                default = "";
                example = ''
                  MinAlertLevel = suggestion
                  [*]
                  BasedOnStyles = Vale
                '';
              };
            configPath =
              mkOption {
                type = types.str;
                description = "Path to the config file.";
                default = "";
              };
            flags =
              mkOption {
                type = types.str;
                description = "Flags passed to vale.";
                default = "";
              };
          };
        };
      };
      woodpecker-cli-lint = mkOption {
        description = "`woodpecker-cli lint` hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            workflowPath = mkOption {
              type = types.str;
              description = ''
                Path to the workflow config file/directory. If not set, the program
                looks for `.woodpecker.ya?ml` file or `.woodpecker` directory.
              '';
              default = "";
              example = ".woodpecker.yml";
            };
            strict = mkEnableOption "" // {
              description = "Whether to treat warnings as errors.";
            };
            pluginsPrivileged = mkOption {
              type = types.commas;
              description = "List of plugins, allowed to run in privileged mode";
              default = "";
            };
            pluginsTrustedClone = mkOption {
              type = types.commas;
              description = ''
                List of plugins, that are trusted to handle Git credentials in cloning steps.
                If not set, the program defaults to
                "docker.io/woodpeckerci/plugin-git:2.6.3,docker.io/woodpeckerci/plugin-git,quay.io/woodpeckerci/plugin-git".
              '';
              default = "";
            };
          };
        };
      };
      yamlfmt = mkOption {
        description = "yamlfmt hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            configPath =
              mkOption {
                type = types.str;
                description = "Path to a custom configuration file.";
                # An empty string translates to yamlfmt looking for a configuration file in the
                # following locations (by order of preference):
                # a file named .yamlfmt, yamlfmt.yml, yamlfmt.yaml, .yamlfmt.yaml or .yamlfmt.yml in the current working directory
                # See details [here](https://github.com/google/yamlfmt/blob/main/docs/config-file.md#config-file-discovery)
                default = "";
                example = ".yamlfmt";
              };
            lint-only =
              mkOption {
                type = types.bool;
                description = "Only lint the files, do not format them in place.";
                default = true;
              };
          };
        };
      };
      yamllint = mkOption {
        description = "yamllint hook";
        type = types.submodule {
          imports = [ hookModule ];
          options.settings = {
            # `list-files` is not useful for a pre-commit hook as it always exits with exit code 0
            # `no-warnings` is not useful for a pre-commit hook as it exits with exit code 2 and the hook
            # therefore fails when warnings level problems are detected but there is no output
            configuration = mkOption {
              type = types.str;
              description = "Multiline-string configuration passed as config file. If set, configuration file set in `yamllint.settings.configPath` gets ignored.";
              default = "";
              example = ''
                ---

                extends: relaxed

                rules:
                  indentation: enable
              '';
            };
            configData = mkOption {
              type = types.str;
              description = "Serialized YAML object describing the configuration.";
              default = "";
              example = "{extends: relaxed, rules: {line-length: {max: 120}}}";
            };
            configPath = mkOption {
              type = types.str;
              description = "Path to a custom configuration file.";
              # An empty string translates to yamllint looking for a configuration file in the
              # following locations (by order of preference):
              # a file named .yamllint, .yamllint.yaml or .yamllint.yml in the current working directory
              # a filename referenced by $YAMLLINT_CONFIG_FILE, if set
              # a file named $XDG_CONFIG_HOME/yamllint/config or ~/.config/yamllint/config, if present
              default = "";
            };
            format = mkOption {
              type = types.enum [ "parsable" "standard" "colored" "github" "auto" ];
              description = "Format for parsing output.";
              default = "auto";
            };
            preset = mkOption {
              type = types.enum [ "default" "relaxed" ];
              description = "The configuration preset to use.";
              default = "default";
            };
            strict = mkOption {
              type = types.bool;
              description = "Return non-zero exit code on warnings as well as errors.";
              default = true;
            };
          };
        };
      };
    };

  config.warnings =
    lib.optional cfg.hooks.rome.enable ''
      The hook `hooks.rome` has been renamed to `hooks.biome`.
    '';

  # PLEASE keep this sorted alphabetically.
  config.hooks = mapAttrs (_: mapAttrs (_: mkDefault))
    {
      actionlint =
        {
          name = "actionlint";
          description = "Static checker for GitHub Actions workflow files";
          files = "^.github/workflows/";
          types = [ "yaml" ];
          package = tools.actionlint;
          entry = "${hooks.actionlint.package}/bin/actionlint";
          formatter = false;
        };
      action-validator =
        {
          name = "action-validator";
          description = "Tool to validate GitHub Action and Workflow YAML files";
          files = "^.github/(actions|workflows)/";
          types = [ "yaml" ];
          package = tools.action-validator;
          entry = "${hooks.action-validator.package}/bin/action-validator";
          formatter = false;
        };
      air =
        {
          name = "air";
          description = "An extremely fast R code formatter.";
          package = tools.air;
          entry = "${hooks.air.package}/bin/air format";
          files = "\\.[rR]$";
          types = [ "file" "r" ];
        };
      alejandra =
        {
          name = "alejandra";
          description = "The Uncompromising Nix Code Formatter";
          package = tools.alejandra;
          entry =
            let
              cmdArgs =
                mkCmdArgs (with hooks.alejandra.settings; [
                  [ check "--check" ]
                  [ (configPath != null) "--experimental-config ${configPath}" ]
                  [ (exclude != [ ]) "--exclude ${lib.strings.concatStringsSep " --exclude " (map lib.escapeShellArg (lib.unique exclude))}" ]
                  [ (verbosity == "quiet") "-q" ]
                  [ (verbosity == "silent") "-qq" ]
                  [ (threads != null) "--threads ${toString threads}" ]
                ]);
            in
            "${hooks.alejandra.package}/bin/alejandra ${cmdArgs}";
          files = "\\.nix$";
        };
      annex =
        {
          name = "annex";
          description = "Runs the git-annex hook for large file support";
          package = tools.git-annex;
          entry = "${hooks.annex.package}/bin/git-annex pre-commit";
        };
      ansible-lint =
        {
          name = "ansible-lint";
          description = "Ansible linter";
          package = tools.ansible-lint;
          entry =
            let
              cmdArgs =
                mkCmdArgs [
                  [ (hooks.ansible-lint.settings.configPath != "") "-c ${hooks.ansible-lint.settings.configPath}" ]
                ];
            in
            "${hooks.ansible-lint.package}/bin/ansible-lint ${cmdArgs}";
          files = if hooks.ansible-lint.settings.subdir != "" then "${hooks.ansible-lint.settings.subdir}/" else "";
          pass_filenames = false;
        };
      autoflake =
        {
          name = "autoflake";
          description = "Remove unused imports and variables from Python code";

          package = tools.autoflake;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.autoflake "/bin/autoflake";
            in
            "${binPath} ${hooks.autoflake.settings.flags}";
          types = [ "python" ];
        };
      biome =
        {
          name = "biome";
          description = "A toolchain for web projects, aimed to provide functionalities to maintain them";
          types_or = [ "javascript" "jsx" "ts" "tsx" "json" ];

          package = tools.biome;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.biome "/bin/biome";
              cmdArgs =
                mkCmdArgs [
                  [ (hooks.biome.settings.write) "--write" ]
                  [ (hooks.biome.settings.configPath != "") "--config-path ${hooks.biome.settings.configPath}" ]
                  [ (hooks.biome.settings.flags != "") hooks.biome.settings.flags ]
                ];
            in
            "${binPath} check ${cmdArgs}";
        };
      bats =
        {
          name = "bats";
          description = "Run bash unit tests";
          types = [ "shell" ];
          types_or = [ "bats" "bash" ];
          package = tools.bats;
          entry = "${hooks.bats.package}/bin/bats -p";
          formatter = false;
        };
      beautysh =
        {
          name = "beautysh";
          description = "Format shell files";
          types = [ "shell" ];
          package = tools.beautysh;
          entry = "${hooks.beautysh.package}/bin/beautysh";
        };
      black =
        {
          name = "black";
          description = "The uncompromising Python code formatter";
          package = tools.black;
          entry = "${hooks.black.package}/bin/black ${hooks.black.settings.flags}";
          types = [ "file" "python" ];
        };
      cabal-fmt =
        {
          name = "cabal-fmt";
          description = "Format Cabal files";
          package = tools.cabal-fmt;
          entry = "${hooks.cabal-fmt.package}/bin/cabal-fmt --inplace";
          files = "\\.cabal$";
        };
      cabal-gild =
        {
          name = "cabal-gild";
          description = "Format Cabal files";
          package = tools.cabal-gild;
          entry =
            let
              script = pkgs.writeShellScript "precommit-cabal-gild" ''
                for file in "$@"; do
                    ${hooks.cabal-gild.package}/bin/cabal-gild --io="$file"
                done
              '';
            in
            builtins.toString script;
          files = "\\.cabal$";
        };
      cabal2nix =
        {
          name = "cabal2nix";
          description = "Run `cabal2nix` on all `*.cabal` files to generate corresponding `.nix` files";
          package = tools.cabal2nix-dir;
          entry = "${hooks.cabal2nix.package}/bin/cabal2nix-dir --outputFileName=${hooks.cabal2nix.settings.outputFilename}";
          files = "\\.cabal$";
          after = [ "hpack" ];
        };
      cargo-check =
        {
          name = "cargo-check";
          description = "Check the cargo package for errors";
          package = tools.cargo;
          entry = "${hooks.cargo-check.package}/bin/cargo check ${cargoManifestPathArg}";
          files = "\\.rs$";
          pass_filenames = false;
          formatter = false;
        };
      cargo-sort =
        {
          name = "cargo-sort";
          description = "Ensure Cargo.toml is sorted.";
          package = tools.cargo-sort;
          entry = "${hooks.cargo-sort.package}/bin/cargo-sort";
          files = "Cargo\\.toml";
          types = [ "file" "toml" ];
          pass_filenames = false;
        };
      chart-testing =
        {
          name = "chart-testing";
          description = "CLI tool for linting and testing Helm charts";
          files = "^charts/";
          package = tools.chart-testing;
          entry = "${hooks.chart-testing.package}/bin/ct lint --all --skip-helm-dependencies";
          pass_filenames = false;
          formatter = false;
        };
      checkmake = {
        name = "checkmake";
        description = "Experimental linter/analyzer for Makefiles";
        types = [ "makefile" ];
        package = tools.checkmake;
        entry = "${hooks.checkmake.package}/bin/checkmake";
        formatter = false;
      };
      check-added-large-files =
        {
          name = "check-added-large-files";
          description = "Prevent very large files to be committed (e.g. binaries).";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-added-large-files.package}/bin/check-added-large-files";
          stages = [ "pre-commit" "pre-push" "manual" ];
          formatter = false;
        };
      check-builtin-literals =
        {
          name = "check-builtin-literals";
          description = "Require literal syntax when initializing empty or zero builtin types in Python.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-builtin-literals.package}/bin/check-builtin-literals";
          types = [ "python" ];
          formatter = false;
        };
      check-case-conflicts =
        {
          name = "check-case-conflicts";
          description = "Check for files that would conflict in case-insensitive filesystems.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-case-conflicts.package}/bin/check-case-conflict";
          types = [ "file" ];
          formatter = false;
        };
      check-docstring-first =
        {
          name = "check-docstring-above";
          description = "Check that all docstrings appear above the code.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-docstring-first.package}/bin/check-docstring-first";
          types = [ "python" ];
          formatter = false;
        };
      check-executables-have-shebangs =
        {
          name = "check-executables-have-shebangs";
          description = "Ensure that all non-binary executables have shebangs.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-executables-have-shebangs.package}/bin/check-executables-have-shebangs";
          types = [ "text" "executable" ];
          stages = [ "pre-commit" "pre-push" "manual" ];
          formatter = false;
        };
      check-json =
        {
          name = "check-json";
          description = "Check syntax of JSON files.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-json.package}/bin/check-json";
          types = [ "json" ];
          formatter = false;
        };
      check-merge-conflicts =
        {
          name = "check-merge-conflicts";
          description = "Check for files that contain merge conflict strings.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-merge-conflicts.package}/bin/check-merge-conflict";
          types = [ "text" ];
          formatter = false;
        };
      check-python =
        {
          name = "check-python";
          description = "Check syntax of Python file by parsing Python abstract syntax tree.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-python.package}/bin/check-ast";
          types = [ "python" ];
          formatter = false;
        };
      check-shebang-scripts-are-executable =
        {
          name = "check-shebang-scripts-are-executable";
          description = "Ensure that all (non-binary) files with a shebang are executable.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-shebang-scripts-are-executable.package}/bin/check-shebang-scripts-are-executable";
          types = [ "text" ];
          stages = [ "pre-commit" "pre-push" "manual" ];
          formatter = false;
        };
      check-symlinks =
        {
          name = "check-symlinks";
          description = "Find broken symlinks.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-symlinks.package}/bin/check-symlinks";
          types = [ "symlink" ];
          formatter = false;
        };
      check-toml =
        {
          name = "check-toml";
          description = "Check syntax of TOML files.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-toml.package}/bin/check-toml";
          types = [ "toml" ];
          formatter = false;
        };
      check-vcs-permalinks =
        {
          name = "check-vcs-permalinks";
          description = "Ensure that links to VCS websites are permalinks.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-vcs-permalinks.package}/bin/check-vcs-permalinks";
          types = [ "text" ];
          formatter = false;
        };
      check-xml =
        {
          name = "check-xml";
          description = "Check syntax of XML files.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-xml.package}/bin/check-xml";
          types = [ "xml" ];
          formatter = false;
        };
      check-yaml =
        {
          name = "check-yaml";
          description = "Check syntax of YAML files.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.check-yaml.package}/bin/check-yaml --multi";
          types = [ "yaml" ];
          formatter = false;
        };
      chktex =
        {
          name = "chktex";
          description = "LaTeX semantic checker";
          types = [ "file" "tex" ];
          package = tools.chktex;
          entry = "${hooks.chktex.package}/bin/chktex";
          formatter = false;
        };
      circleci =
        {
          name = "circleci";
          description = "Validate CircleCI config files.";
          package = tools.circleci-cli;
          entry = builtins.toString (pkgs.writeShellScript "precommit-circleci" ''
            set -e
            failed=false
            for file in "$@"; do
              if ! ${hooks.circleci.package}/bin/circleci config validate "$file" 2>&1
              then
                echo "Config file at $file is invalid, check the errors above."
                failed=true
              fi
            done
            if [[ $failed == "true" ]]; then
              exit 1
            fi
          '');
          files = "^.circleci/";
          types = [ "yaml" ];
          formatter = false;
        };
      clang-format =
        {
          name = "clang-format";
          description = "Format your code using `clang-format`.";
          package = tools.clang-tools;
          entry = "${hooks.clang-format.package}/bin/clang-format -style=file -i";
          # Source:
          # https://github.com/pre-commit/mirrors-clang-format/blob/46516e8f532c8f2d55e801c34a740ebb8036365c/.pre-commit-hooks.yaml
          types_or = [
            "c"
            "c++"
            "c#"
            "cuda"
            "java"
            "javascript"
            "json"
            "objective-c"
            "proto"
          ];
        };
      clang-tidy = {
        name = "clang-tidy";
        description = "Static analyzer for C++ code.";
        package = tools.clang-tools;
        entry = "${hooks.clang-tidy.package}/bin/clang-tidy --fix";
        types_or = [ "c" "c++" "c#" "objective-c" ];
      };
      clippy =
        let
          inherit (hooks.clippy) packageOverrides;
          wrapper = pkgs.symlinkJoin {
            name = "clippy-wrapped";
            paths = [ packageOverrides.clippy ];
            nativeBuildInputs = [ pkgs.makeWrapper ];
            postBuild = ''
              wrapProgram $out/bin/cargo-clippy \
                --prefix PATH : ${lib.makeBinPath [ packageOverrides.cargo ]}
            '';
          };
        in
        {
          name = "clippy";
          description = "Lint Rust code.";
          package = wrapper;
          packageOverrides = { cargo = tools.cargo; clippy = tools.clippy; };
          entry = "${hooks.clippy.package}/bin/cargo-clippy clippy ${cargoManifestPathArg} ${lib.optionalString hooks.clippy.settings.offline "--offline"} ${lib.optionalString hooks.clippy.settings.allFeatures "--all-features"} ${hooks.clippy.settings.extraArgs} -- ${lib.optionalString hooks.clippy.settings.denyWarnings "-D warnings"} ${lib.concatMapStringsSep " " (lint: "-A ${lib.escapeShellArg lint}") hooks.clippy.settings.allowedLints}";
          files = "\\.rs$";
          pass_filenames = false;
        };
      cljfmt =
        {
          name = "cljfmt";
          description = "A tool for formatting Clojure code.";
          package = tools.cljfmt;
          entry = "${hooks.cljfmt.package}/bin/cljfmt fix";
          types_or = [ "clojure" "clojurescript" "edn" ];
        };
      cmake-format =
        {
          name = "cmake-format";
          description = "A tool for formatting CMake-files.";
          package = tools.cmake-format;
          entry =
            let
              maybeConfigPath =
                if hooks.cmake-format.settings.configPath == ""
                # Searches automatically for the config path.
                then ""
                else "-C ${hooks.cmake-format.settings.configPath}";
              modeFlag =
                if hooks.cmake-format.settings.inPlace then "--in-place" else "--check";
            in
            "${hooks.cmake-format.package}/bin/cmake-format ${modeFlag} ${maybeConfigPath}";
          files = "\\.cmake$|CMakeLists.txt";
        };
      commitizen =
        {
          name = "commitizen check";
          description = ''
            Check whether the current commit message follows committing rules.
          '';
          package = tools.commitizen;
          entry = "${hooks.commitizen.package}/bin/cz check --allow-abort --commit-msg-file";
          stages = [ "commit-msg" ];
          formatter = false;
        };
      comrak = {
        name = "comrak";
        description = "A 100% CommonMark-compatible GitHub Flavored Markdown formatter";
        package = tools.comrak;
        entry = "${lib.getExe hooks.comrak.package} --inplace";
        types = [ "markdown" ];
      };
      conform = {
        name = "conform enforce";
        description = "Policy enforcement for commits.";
        package = tools.conform;
        entry = "${hooks.conform.package}/bin/conform enforce --commit-msg-file";
        stages = [ "commit-msg" ];
        formatter = false;
      };
      convco = {
        name = "convco";
        package = tools.convco;
        entry =
          let
            cmdArgs =
              mkCmdArgs (with hooks.convco.settings; [
                [ (configPath != null) "--config ${configPath}" ]
              ]);
            convco = hooks.convco.package;
            script = pkgs.writeShellScript "precommit-convco" ''
              cat $1 | ${convco}/bin/convco check --from-stdin ${cmdArgs}
            '';
            # need version >= 0.4.0 for the --from-stdin flag
            toolVersionCheck = lib.versionAtLeast convco.version "0.4.0";
          in
          lib.throwIfNot toolVersionCheck "The version of Nixpkgs used by git-hooks.nix does not have the `convco` package (>=0.4.0). Please use a more recent version of Nixpkgs."
            builtins.toString
            script;
        stages = [ "commit-msg" ];
        formatter = false;
      };
      credo = {
        name = "credo";
        description = "Runs a static code analysis using Credo";
        package = tools.elixir;
        entry =
          let strict = if hooks.credo.settings.strict then "--strict" else "";
          in "${hooks.credo.package}/bin/mix credo ${strict}";
        files = "\\.exs?$";
        formatter = false;
      };
      crystal = {
        name = "crystal";
        description = "A tool that automatically formats Crystal source code";
        package = tools.crystal;
        entry = "${hooks.crystal.package}/bin/crystal tool format";
        files = "\\.cr$";
      };
      cue-fmt = {
        name = "cue fmt";
        description = "Format CUE files";
        package = tools.cue;
        entry = "${hooks.cue-fmt.package}/bin/cue fmt";
        files = "\\.cue$";
      };
      cspell =
        {
          name = "cspell";
          description = "A Spell Checker for Code";
          package = tools.cspell;
          entry = "${hooks.cspell.package}/bin/cspell";
          formatter = false;
        };
      dart-analyze = {
        name = "dart analyze";
        description = "Dart analyzer";
        package = tools.dart;
        entry = "${hooks.dart-analyze.package}/bin/dart analyze";
        types = [ "dart" ];
        formatter = false;
      };
      dart-format = {
        name = "dart format";
        description = "Dart formatter";
        package = tools.dart;
        entry = "${hooks.dart-format.package}/bin/dart format";
        types = [ "dart" ];
      };
      deadnix =
        {
          name = "deadnix";
          description = "Scan Nix files for dead code (unused variable bindings).";
          package = tools.deadnix;
          entry =
            let
              cmdArgs =
                mkCmdArgs (with hooks.deadnix.settings; [
                  [ noLambdaArg "--no-lambda-arg" ]
                  [ noLambdaPatternNames "--no-lambda-pattern-names" ]
                  [ noUnderscore "--no-underscore" ]
                  [ quiet "--quiet" ]
                  [ hidden "--hidden" ]
                  [ edit "--edit" ]
                  [ (exclude != [ ]) "--exclude ${lib.escapeShellArgs exclude}" ]
                ]);
            in
            "${hooks.deadnix.package}/bin/deadnix ${cmdArgs} --fail";
          files = "\\.nix$";
        };
      denofmt =
        {
          name = "denofmt";
          description = "Auto-format JavaScript, TypeScript, Markdown, and JSON files.";
          types_or = [ "javascript" "jsx" "ts" "tsx" "markdown" "json" ];
          package = tools.deno;
          entry =
            let
              cmdArgs =
                mkCmdArgs [
                  [ (!hooks.denofmt.settings.write) "--check" ]
                  [ (hooks.denofmt.settings.configPath != "") "-c ${hooks.denofmt.settings.configPath}" ]
                ];
            in
            "${hooks.denofmt.package}/bin/deno fmt ${cmdArgs}";
        };
      denolint =
        {
          name = "denolint";
          description = "Lint JavaScript/TypeScript source code.";
          types_or = [ "javascript" "jsx" "ts" "tsx" ];
          package = tools.deno;
          entry =
            let
              cmdArgs =
                mkCmdArgs [
                  [ (hooks.denolint.settings.format == "compact") "--compact" ]
                  [ (hooks.denolint.settings.format == "json") "--json" ]
                  [ (hooks.denolint.settings.configPath != "") "-c ${hooks.denolint.settings.configPath}" ]
                ];
            in
            "${hooks.denolint.package}/bin/deno lint ${cmdArgs}";
        };
      detect-aws-credentials =
        {
          name = "detect-aws-credentials";
          description = "Detect AWS credentials from the AWS cli credentials file.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.detect-aws-credentials.package}/bin/detect-aws-credentials --allow-missing-credentials";
          types = [ "text" ];
          formatter = false;
        };
      detect-private-keys =
        {
          name = "detect-private-keys";
          description = "Detect the presence of private keys.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.detect-private-keys.package}/bin/detect-private-key";
          types = [ "text" ];
          formatter = false;
        };
      dhall-format = {
        name = "dhall-format";
        description = "Dhall code formatter.";
        package = tools.dhall;
        entry = "${hooks.dhall-format.package}/bin/dhall format";
        files = "\\.dhall$";
      };
      dialyzer = {
        name = "dialyzer";
        description = "Runs a static code analysis using Dialyzer";
        package = tools.elixir;
        entry = "${hooks.dialyzer.package}/bin/mix dialyzer";
        files = "\\.exs?$";
        formatter = false;
      };
      dune-fmt = {
        name = "dune-fmt";
        description = "Runs Dune's formatters on the code tree.";
        package = tools.dune-fmt;
        entry =
          let
            auto-promote = if hooks.dune-fmt.settings.auto-promote then "--auto-promote" else "";
            run-dune-fmt = pkgs.writeShellApplication {
              name = "run-dune-fmt";
              runtimeInputs = hooks.dune-fmt.settings.extraRuntimeInputs;
              text = "${hooks.dune-fmt.package}/bin/dune-fmt ${auto-promote}";
            };
          in
          "${run-dune-fmt}/bin/run-dune-fmt";
        pass_filenames = false;
      };
      dune-opam-sync = {
        name = "dune/opam sync";
        description = "Check that Dune-generated OPAM files are in sync.";
        package = tools.dune-build-opam-files;
        entry = "${hooks.dune-opam-sync.package}/bin/dune-build-opam-files";
        files = "(\\.opam$)|(\\.opam.template$)|((^|/)dune-project$)";
        ## We don't pass filenames because they can only be misleading. Indeed,
        ## we need to re-run `dune build` for every `*.opam` file, but also when
        ## the `dune-project` file has changed.
        pass_filenames = false;
      };
      eclint =
        {
          name = "eclint";
          description = "EditorConfig linter written in Go.";
          types = [ "file" ];
          package = tools.eclint;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.eclint.settings; [
                    [ fix "-fix" ]
                    [ summary "-summary" ]
                    [ (color != "auto") "-color ${color}" ]
                    [ (exclude != [ ]) "-exclude ${lib.escapeShellArgs exclude}" ]
                    [ (verbosity != 0) "-verbosity ${toString verbosity}" ]
                  ]);
            in
            "${hooks.eclint.package}/bin/eclint ${cmdArgs}";
        };
      editorconfig-checker =
        {
          name = "editorconfig-checker";
          description = "Verify that the files are in harmony with the `.editorconfig`.";
          package = tools.editorconfig-checker;
          entry = "${hooks.editorconfig-checker.package}/bin/editorconfig-checker";
          types = [ "file" ];
          formatter = false;
        };
      end-of-file-fixer =
        {
          name = "end-of-file-fixer";
          description = "Ensures that a file is either empty, or ends with a single newline.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.end-of-file-fixer.package}/bin/end-of-file-fixer";
          types = [ "text" ];
        };
      elm-format =
        {
          name = "elm-format";
          description = "Format Elm files.";
          package = tools.elm-format;
          entry = "${hooks.elm-format.package}/bin/elm-format --yes --elm-version=0.19";
          files = "\\.elm$";
        };
      elm-review =
        {
          name = "elm-review";
          description = "Analyzes Elm projects, to help find mistakes before your users find them.";
          package = tools.elm-review;
          entry = "${hooks.elm-review.package}/bin/elm-review";
          files = "\\.elm$";
          pass_filenames = false;
        };
      elm-test =
        {
          name = "elm-test";
          description = "Run unit tests and fuzz tests for Elm code.";
          package = tools.elm-test;
          entry = "${hooks.elm-test.package}/bin/elm-test";
          files = "\\.elm$";
          pass_filenames = false;
          formatter = false;
        };
      eslint =
        {
          name = "eslint";
          description = "Find and fix problems in your JavaScript code.";

          package = tools.eslint;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.eslint "/bin/eslint";
            in
            "${binPath} --fix";
          files = "${hooks.eslint.settings.extensions}";
        };
      fix-byte-order-marker =
        {
          name = "fix-byte-order-marker";
          description = "Remove UTF-8 byte order marker.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.fix-byte-order-marker.package}/bin/fix-byte-order-marker";
          types = [ "text" ];
        };
      fix-encoding-pragma =
        {
          name = "fix-encoding-pragma";
          description = "Adds # -*- coding: utf-8 -*- to the top of Python files.'";
          package = tools.pre-commit-hooks;
          entry = "${hooks.fix-encoding-pragma.package}/bin/fix-encoding-pragma";
          types = [ "python" ];
        };
      flake8 =
        let
          extendIgnoreStr =
            if lib.lists.length hooks.flake8.settings.extendIgnore > 0
            then "--extend-ignore " + builtins.concatStringsSep "," hooks.flake8.settings.extendIgnore
            else "";
        in
        {
          name = "flake8";
          description = "Check the style and quality of Python files.";

          package = tools.flake8;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.flake8 "/bin/flake8";
            in
            "${binPath} --format ${hooks.flake8.settings.format} ${extendIgnoreStr}";
          types = [ "python" ];
          formatter = false;
        };
      flake-checker = {
        name = "flake-checker";
        description = "Run health checks on your flake-powered Nix projects.";
        package = tools.flake-checker;
        entry = "${hooks.flake-checker.package}/bin/flake-checker -f";
        files = "(^flake\\.nix$|^flake\\.lock$)";
        pass_filenames = false;
        formatter = false;
      };
      flynt =
        {
          name = "flynt";
          description = "CLI tool to convert a python project's %-formatted strings to f-strings.";
          package = tools.flynt;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.flynt "/bin/flynt";
              cmdArgs =
                mkCmdArgs (with hooks.flynt.settings; [
                  [ aggressive "--aggressive" ]
                  [ dry-run "--dry-run" ]
                  [ (exclude != [ ]) "--exclude ${lib.escapeShellArgs exclude}" ]
                  [ fail-on-change "--fail-on-change" ]
                  [ (line-length != null) "--line-length ${toString line-length}" ]
                  [ no-multiline "--no-multiline" ]
                  [ quiet "--quiet" ]
                  [ string "--string" ]
                  [ transform-concats "--transform-concats" ]
                  [ verbose "--verbose" ]
                ]);
            in
            "${binPath} ${cmdArgs}";
          types = [ "python" ];
        };
      forbid-new-submodules =
        {
          name = "forbid-new-submodules";
          description = "Prevent addition of new Git submodules.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.forbid-new-submodules.package}/bin/forbid-new-submodules";
          types = [ "directory" ];
          formatter = false;
        };
      fourmolu =
        {
          name = "fourmolu";
          description = "Haskell code prettifier.";
          package = tools.fourmolu;
          entry =
            "${hooks.fourmolu.package}/bin/fourmolu --mode inplace ${
lib.escapeShellArgs (lib.concatMap (ext: [ "--ghc-opt" "-X${ext}" ]) hooks.fourmolu.settings.defaultExtensions)
}";
          files = "\\.l?hs(-boot)?$";
        };
      fprettify = {
        name = "fprettify";
        description = "Auto-formatter for modern Fortran code.";
        types = [ "fortran " ];
        package = tools.fprettify;
        entry = "${hooks.fprettify.package}/bin/fprettify";
      };
      gitleaks = {
        name = "gitleaks";
        description = "Detect hardcoded secrets using Gitleaks";
        entry = lib.getExe hooks.gitleaks.package;
        package = tools.gitleaks;
        args = [ "git" "--pre-commit" "--redact" "--staged" "--verbose" ];
        pass_filenames = false;
        formatter = false;
      };
      gitlint = {
        name = "gitlint";
        description = "Linting for your git commit messages";
        package = tools.gitlint;
        entry = "${hooks.gitlint.package}/bin/gitlint --staged --msg-filename";
        stages = [ "commit-msg" ];
        formatter = false;
      };
      gofmt =
        {
          name = "gofmt";
          description = "A tool that automatically formats Go source code";
          package = tools.go;
          entry =
            let
              script = pkgs.writeShellScript "precommit-gofmt" ''
                set -e
                failed=false
                for file in "$@"; do
                    # redirect stderr so that violations and summaries are properly interleaved.
                    if ! ${hooks.gofmt.package}/bin/gofmt -l -w "$file" 2>&1
                    then
                        failed=true
                    fi
                done
                if [[ $failed == "true" ]]; then
                    exit 1
                fi
              '';
            in
            builtins.toString script;
          files = "\\.go$";
        };
      golangci-lint = {
        name = "golangci-lint";
        description = "Fast linters runner for Go.";
        package = tools.golangci-lint;
        entry =
          let
            script = pkgs.writeShellScript "precommit-golangci-lint" ''
              set -e
              for dir in $(echo "$@" | xargs -n1 dirname | sort -u); do
                ${hooks.golangci-lint.package}/bin/golangci-lint run ./"$dir"
              done
            '';
          in
          builtins.toString script;
        files = "\\.go$";
        # to avoid multiple invocations of the same directory input, provide
        # all file names in a single run.
        require_serial = true;
      };
      golines =
        {
          name = "golines";
          description = "A golang formatter that fixes long lines";
          package = tools.golines;
          entry =
            let
              script = pkgs.writeShellScript "precommit-golines" ''
                set -e
                failed=false
                for file in "$@"; do
                    # redirect stderr so that violations and summaries are properly interleaved.
                    if ! ${hooks.golines.package}/bin/golines ${hooks.golines.settings.flags} -w "$file" 2>&1
                    then
                        failed=true
                    fi
                done
                if [[ $failed == "true" ]]; then
                    exit 1
                fi
              '';
            in
            builtins.toString script;
          files = "\\.go$";
        };
      google-java-format = {
        name = "google-java-format";
        description = "Reformats Java source code to comply with Google Java Style";
        package = tools.google-java-format;
        entry = "${hooks.google-java-format.package}/bin/google-java-format --replace --set-exit-if-changed ${hooks.google-java-format.settings.flags}";
        files = "\\.java$";
      };
      gotest = {
        name = "gotest";
        description = "Run go tests";
        package = tools.go;
        entry =
          let
            script = pkgs.writeShellScript "precommit-gotest" ''
              set -e
              # find all directories that contain tests
              dirs=()
              for file in "$@"; do
                # either the file is a test
                if [[ "$file" = *_test.go ]]; then
                  dirs+=("$(dirname "$file")")
                  continue
                fi

                # or the file has an associated test
                filename="''${file%.go}"
                test_file="''${filename}_test.go"
                if [[ -f "$test_file"  ]]; then
                  dirs+=("$(dirname "$test_file")")
                  continue
                fi
              done

              # ensure we are not duplicating dir entries
              IFS=$'\n' sorted_dirs=($(sort -u <<<"''${dirs[*]}")); unset IFS

              # test each directory one by one
              for dir in "''${sorted_dirs[@]}"; do
                  ${hooks.gotest.package}/bin/go test ${hooks.gotest.settings.flags} "./$dir"
              done
            '';
          in
          builtins.toString script;
        files = "\\.go$";
        # to avoid multiple invocations of the same directory input, provide
        # all file names in a single run.
        require_serial = true;
        formatter = false;
      };
      govet =
        {
          name = "govet";
          description = "Checks correctness of Go programs.";
          package = tools.go;
          entry =
            let
              # go vet requires package (directory) names as inputs.
              script = pkgs.writeShellScript "precommit-govet" ''
                set -e
                for dir in $(echo "$@" | xargs -n1 dirname | sort -u); do
                  ${hooks.govet.package}/bin/go vet -C ./"$dir"
                done
              '';
            in
            builtins.toString script;
          # to avoid multiple invocations of the same directory input, provide
          # all file names in a single run.
          require_serial = true;
          files = "\\.go$";
          formatter = false;
        };
      gptcommit = {
        name = "gptcommit";
        description = "Generate a commit message using GPT3.";
        package = tools.gptcommit;
        entry =
          let
            script = pkgs.writeShellScript "precommit-gptcomit" ''
              ${hooks.gptcommit.package}/bin/gptcommit prepare-commit-msg --commit-source \
                "$PRE_COMMIT_COMMIT_MSG_SOURCE" --commit-msg-file "$1"
            '';
          in
          toString script;
        stages = [ "prepare-commit-msg" ];
      };
      hadolint =
        {
          name = "hadolint";
          description = "Dockerfile linter, validate inline bash.";
          package = tools.hadolint;
          entry = "${hooks.hadolint.package}/bin/hadolint";
          files = "Dockerfile$";
          formatter = false;
        };
      headache =
        {
          name = "headache";
          description = "Lightweight tool for managing headers in source code files.";
          ## NOTE: Supported `files` are taken from
          ## https://github.com/Frama-C/headache/blob/master/config_builtin.txt
          files = "(\\.ml[ily]?$)|(\\.fmli?$)|(\\.[chy]$)|(\\.tex$)|(Makefile)|(README)|(LICENSE)";
          package = tools.headache;
          entry = "${hooks.headache.package}/bin/headache -h ${hooks.headache.settings.header-file}";
        };
      hindent =
        {
          name = "hindent";
          description = "Haskell code prettifier.";
          package = tools.hindent;
          entry = "${hooks.hindent.package}/bin/hindent";
          files = "\\.l?hs(-boot)?$";
        };
      hledger-fmt =
        {
          name = "hledger-fmt";
          description = "Opinionated hledger's journal files formatter.";
          package = tools.hledger-fmt;
          entry =
            let
              cmdArgs = mkCmdArgs (
                with hooks.hledger-fmt.settings; [
                  [ fix "--fix" ]
                ]
              );
            in
            "${hooks.hledger-fmt.package}/bin/hledger-fmt ${cmdArgs}";
          files = "\\.(hledger|journal|j)$";
        };
      hlint =
        {
          name = "hlint";
          description = "HLint gives suggestions on how to improve your source code.";
          package = tools.hlint;
          entry = "${hooks.hlint.package}/bin/hlint${if hooks.hlint.settings.hintFile == null then "" else " --hint=${hooks.hlint.settings.hintFile}"}";
          files = "\\.l?hs(-boot)?$";
        };
      hpack =
        {
          name = "hpack";
          description = "`hpack` converts package definitions in the hpack format (`package.yaml`) to Cabal files.";
          package = tools.hpack-dir;
          entry = "${hooks.hpack.package}/bin/hpack-dir --${if hooks.hpack.settings.silent then "silent" else "verbose"}";
          files = "(\\.l?hs(-boot)?$)|(\\.cabal$)|((^|/)package\\.yaml$)";
          # We don't pass filenames because they can only be misleading.
          # Indeed, we need to rerun `hpack` in every directory:
          # 1. In which there is a *.cabal file, or
          # 2. Below which there are haskell files, or
          # 3. In which there is a package.yaml that references haskell files
          #    that have been changed at arbitrary locations specified in that
          #    file.
          # In other words: We have no choice but to always run `hpack` on every `package.yaml` directory.
          pass_filenames = false;
        };
      html-tidy =
        {
          name = "html-tidy";
          description = "HTML linter.";
          package = tools.html-tidy;
          entry = "${hooks.html-tidy.package}/bin/tidy -quiet -errors";
          files = "\\.html$";
        };
      hunspell =
        {
          name = "hunspell";
          description = "Spell checker and morphological analyzer.";
          package = tools.hunspell;
          entry = "${hooks.hunspell.package}/bin/hunspell -l";
          files = "\\.((txt)|(html)|(xml)|(md)|(org)|(rst)|(tex)|(odf)|\\d)$";
          formatter = false;
        };
      isort =
        {
          name = "isort";
          description = "A Python utility / library to sort imports.";
          types = [ "file" "python" ];
          package = tools.isort;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.isort.settings; [
                    [ (profile != "") " --profile ${profile}" ]
                  ]);
            in
            "${hooks.isort.package}/bin/isort${cmdArgs} ${hooks.isort.settings.flags}";
        };
      juliaformatter =
        {
          description = "Run JuliaFormatter.jl against Julia source files";
          files = "\\.jl$";
          package = tools.julia-bin;
          entry = ''
            ${hooks.juliaformatter.package}/bin/julia -e '
            using Pkg
            Pkg.activate(".")
            using JuliaFormatter
            format(ARGS)
            out = Cmd(`git diff --name-only`) |> read |> String
            if out == ""
                exit(0)
            else
                @error "Some files have been formatted !!!"
                write(stdout, out)
                exit(1)
            end'
          '';
        };
      keep-sorted =
        {
          name = "keep-sorted";
          description = "Language-agnostic formatter that sorts lines between two markers in a larger file.";
          types = [ "text" ];
          package = tools.keep-sorted;
          entry = "${hooks.keep-sorted.package}/bin/keep-sorted";
        };
      latexindent =
        {
          name = "latexindent";
          description = "Perl script to add indentation to LaTeX files.";
          types = [ "file" "tex" ];
          package = tools.latexindent;
          entry = "${hooks.latexindent.package}/bin/latexindent ${hooks.latexindent.settings.flags}";
        };
      lacheck =
        let
          script = pkgs.writeShellScript "precommit-mdsh" ''
            for file in $(echo "$@"); do
                "${hooks.lacheck.package}/bin/lacheck" "$file"
            done
          '';
        in
        {
          name = "lacheck";
          description = "A consistency checker for LaTeX documents.";
          types = [ "file" "tex" ];
          package = tools.lacheck;
          entry = "${script}";
          formatter = false;
        };
      lua-ls =
        let
          # .luarc.json has to be in a directory,
          # or lua-language-server will hang forever.
          luarc = pkgs.writeText ".luarc.json" (builtins.toJSON hooks.lua-ls.settings.configuration);
          luarc-dir = pkgs.stdenv.mkDerivation {
            name = "luarc";
            unpackPhase = "true";
            installPhase = ''
              mkdir $out
              cp ${luarc} $out/.luarc.json
            '';
          };
          script = pkgs.writeShellApplication {
            name = "lua-ls-lint";
            runtimeInputs = [ hooks.lua-ls.package pkgs.jq ];
            checkPhase = ""; # The default checkPhase depends on GHC
            text = ''
              set -e
              export logpath="$(mktemp -d)"
              lua-language-server --check $(realpath .) \
                --checklevel="${hooks.lua-ls.settings.checklevel}" \
                --configpath="${luarc-dir}/.luarc.json" \
                --logpath="$logpath"
              if [[ -f $logpath/check.json ]]; then
                echo "+++++++++++++++ lua-language-server diagnostics +++++++++++++++"
                cat $logpath/check.json
                diagnostic_count=$(jq 'length' $logpath/check.json)
                if [ "$diagnostic_count" -gt 0 ]; then
                  exit 1
                fi
              fi
            '';
          };
        in
        {
          name = "lua-ls";
          description = "Uses the lua-language-server CLI to statically type-check and lint Lua code.";
          package = tools.lua-language-server;
          entry = "${script}/bin/lua-ls-lint";
          files = "\\.lua$";
          pass_filenames = false;
          formatter = false;
        };
      luacheck =
        {
          name = "luacheck";
          description = "A tool for linting and static analysis of Lua code.";
          types = [ "file" "lua" ];
          package = tools.luacheck;
          entry = "${hooks.luacheck.package}/bin/luacheck";
          formatter = false;
        };
      lychee = {
        name = "lychee";
        description = "A fast, async, stream-based link checker that finds broken hyperlinks and mail addresses inside Markdown, HTML, reStructuredText, or any other text file or website.";
        package = tools.lychee;
        entry =
          let
            cmdArgs =
              mkCmdArgs
                (with hooks.lychee.settings; [
                  [ (configPath != "") " --config ${configPath}" ]
                ]);
          in
          "${lib.getExe hooks.lychee.package}${cmdArgs} ${hooks.lychee.settings.flags}";
        types = [ "text" ];
        formatter = false;
      };
      markdownlint =
        {
          name = "markdownlint";
          description = "Style checker and linter for markdown files.";
          package = tools.markdownlint-cli;
          entry = "${hooks.markdownlint.package}/bin/markdownlint -c ${pkgs.writeText "markdownlint.json" (builtins.toJSON hooks.markdownlint.settings.configuration)}";
          files = "\\.md$";
        };
      markdownlint-cli2 =
        let
          inherit (hooks.markdownlint-cli2.settings)
            configuration
            configPath
            configPointer
            fix
            no-globs
            flags
            ;
          configFile = pkgs.writeText "config.markdownlint-cli2.jsonc" (builtins.toJSON configuration);
          cmdArgs =
            mkCmdArgs [
              [ (configuration != { }) "--config ${configFile}" ]
              [ (configPath != "" && configuration == { }) "--config ${lib.escapeShellArg configPath}" ]
              [ (configPointer != "") "--configPointer ${lib.escapeShellArg configPointer}" ]
              [ fix "--fix" ]
              [ no-globs "--no-globs" ]
              [ (flags != "") flags ]
            ];
        in
        {
          name = "markdownlint-cli2";
          description = "Checks the style of Markdown/CommonMark files.";
          package = tools.markdownlint-cli2;
          entry = "${lib.getExe hooks.markdownlint-cli2.package}${lib.optionalString (cmdArgs != "") " ${cmdArgs}"}";
          types = [ "markdown" ];
        };
      mdformat = {
        name = "mdformat";
        description = "CommonMark compliant Markdown formatter";
        package = tools.mdformat;
        entry = "${hooks.mdformat.package}/bin/mdformat";
        types = [ "markdown" ];
      };
      mdl =
        {
          name = "mdl";
          description = "A tool to check markdown files and flag style issues.";
          package = tools.mdl;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.mdl.settings; [
                    [ (configPath != "") "--config ${configPath}" ]
                    [ git-recurse "--git-recurse" ]
                    [ ignore-front-matter "--ignore-front-matter" ]
                    [ json "--json" ]
                    [ (rules != [ ]) "--rules ${lib.strings.concatStringsSep "," rules}" ]
                    [ (rulesets != [ ]) "--rulesets ${lib.strings.concatStringsSep "," rulesets}" ]
                    [ show-aliases "--show-aliases" ]
                    [ warnings "--warnings" ]
                    [ skip-default-ruleset "--skip-default-ruleset" ]
                    [ (style != "") "--style ${style}" ]
                    [ (tags != [ ]) "--tags ${lib.strings.concatStringsSep "," tags}" ]
                    [ verbose "--verbose" ]
                  ]);
            in
            "${hooks.mdl.package}/bin/mdl ${cmdArgs}";
          files = "\\.md$";
          formatter = false;
        };
      mdsh =
        let
          script = pkgs.writeShellScript "precommit-mdsh" ''
            for file in $(echo "$@"); do
                ${hooks.mdsh.package}/bin/mdsh -i "$file"
            done
          '';
        in
        {
          name = "mdsh";
          description = "Markdown shell pre-processor.";
          package = tools.mdsh;
          entry = toString script;
          files = "\\.md$";
        };
      mixed-line-endings = {
        name = "mixed-line-endings";
        description = "Resolve mixed line endings.";
        package = tools.pre-commit-hooks;
        entry = "${hooks.mixed-line-endings.package}/bin/mixed-line-ending";
        types = [ "text" ];
      };
      mix-format = {
        name = "mix-format";
        description = "Runs the built-in Elixir syntax formatter";
        package = tools.elixir;
        entry = "${hooks.mix-format.package}/bin/mix format";
        files = "\\.exs?$";
      };
      mix-test = {
        name = "mix-test";
        description = "Runs the built-in Elixir test framework";
        package = tools.elixir;
        entry = "${hooks.mix-test.package}/bin/mix test";
        files = "\\.exs?$";
        formatter = false;
      };
      mkdocs-linkcheck = {
        name = "mkdocs-linkcheck";
        description = "Validate links associated with markdown-based, statically generated websites.";
        package = tools.mkdocs-linkcheck;
        entry =
          let
            binPath = migrateBinPathToPackage hooks.mkdocs-linkcheck "/bin/mkdocs-linkcheck";
            cmdArgs =
              mkCmdArgs
                (with hooks.mkdocs-linkcheck.settings; [
                  [ local-only " --local" ]
                  [ recurse " --recurse" ]
                  [ (extension != "") " --ext ${extension}" ]
                  [ (method != "") " --method ${method}" ]
                  [ (path != "") " ${path}" ]
                ]);
          in
          "${binPath}${cmdArgs}";
        types = [ "text" "markdown" ];
        formatter = false;
      };
      mypy =
        {
          name = "mypy";
          description = "Static type checker for Python";

          package = tools.mypy;
          entry = migrateBinPathToPackage hooks.mypy "/bin/mypy";
          files = "\\.py$";
          formatter = false;
        };
      name-tests-test =
        {
          name = "mypy";
          description = "Verify that Python test files are named correctly.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.name-tests-test.package}/bin/tests_should_end_in_test.py";
          files = "(^|/)tests/.+\\.py$";
          formatter = false;
        };
      nbstripout =
        {
          name = "nbstripout";
          description = "Strip output from Jupyter notebooks";
          package = tools.nbstripout;
          entry = "${hooks.nbstripout.package}/bin/nbstripout";
          files = "\\.ipynb$";
        };
      nil =
        {
          name = "nil";
          description = "Incremental analysis assistant for writing in Nix.";
          package = tools.nil;
          entry =
            let
              cmdArgs = mkCmdArgs (with hooks.nil.settings; [
                [ denyWarnings "--deny-warnings" ]
              ]);
              script = pkgs.writeShellScript "precommit-nil" ''
                errors=false
                echo Checking: $@
                for file in $(echo "$@"); do
                  ${hooks.nil.package}/bin/nil diagnostics ${cmdArgs} "$file"
                  exit_code=$?

                  if [[ $exit_code -ne 0 ]]; then
                    echo \"$file\" failed with exit code: $exit_code
                    errors=true
                  fi
                done
                if [[ $errors == true ]]; then
                  exit 1
                fi
              '';
            in
            builtins.toString script;
          files = "\\.nix$";
          formatter = false;
        };
      nixf-diagnose =
        {
          name = "nixf-diagnose";
          description = "wrapper for nixf-tidy.";
          package = tools.nixf-diagnose;
          entry = "${hooks.nixf-diagnose.package}/bin/nixf-diagnose";
          files = "\\.nix$";
          formatter = false;
        };
      nixfmt =
        {
          name = "nixfmt";
          description = "Official Nix code formatter.";
          package = tools.nixfmt;
          entry =
            let
              nixfmt = hooks.nixfmt.package;
              cmdArgs = mkCmdArgs (with hooks.nixfmt.settings; [
                [ (width != null) "--width=${builtins.toString width}" ]
                [ (indent != null) "--indent=${builtins.toString indent}" ]
              ]);
            in
            "${nixfmt}/bin/nixfmt ${cmdArgs}";
          files = "\\.nix$";
        };
      nixpkgs-fmt =
        {
          name = "nixpkgs-fmt";
          description = "Nix code prettifier.";
          package = tools.nixpkgs-fmt;
          entry = "${hooks.nixpkgs-fmt.package}/bin/nixpkgs-fmt";
          files = "\\.nix$";
        };
      no-commit-to-branch =
        {
          name = "no-commit-to-branch";
          description = "Disallow committing to certain branch/branches.";
          pass_filenames = false;
          always_run = true;
          package = tools.pre-commit-hooks;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.no-commit-to-branch.settings; [
                    [ (branch != [ ]) "--branch ${lib.strings.concatStringsSep " --branch " branch}" ]
                    [ (pattern != [ ]) "--pattern ${lib.strings.concatStringsSep " --pattern " pattern}" ]
                  ]);
            in
            "${hooks.no-commit-to-branch.package}/bin/no-commit-to-branch ${cmdArgs}";
          formatter = false;
        };
      nu-check =
        {
          name = "nu-check";
          description = "Validate and parse Nushell scripts.";
          package = tools.nushell;
          entry =
            let
              asModuleFlag = lib.optionalString hooks.nu-check.settings.asModule "--as-module ";
            in
            "${lib.getExe hooks.nu-check.package} -c 'def main [...files: string] { mut err = false; for f in $files { if not (nu-check --debug ${asModuleFlag}($f | path expand)) { $err = true } }; if $err { exit 1 } }' --";
          files = "\\.nu$";
          formatter = false;
        };
      nu-lint =
        {
          name = "nu-lint";
          description = "A linter for Nushell scripts.";
          package = tools.nu-lint;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.nu-lint.settings; [
                    [ (configPath != null) "--config ${configPath}" ]
                    [ fix "--fix" ]
                  ]);
            in
            "${lib.getExe hooks.nu-lint.package} ${cmdArgs}";
          files = "\\.nu$";
        };
      nufmt =
        {
          name = "nufmt";
          description = "Nushell code formatter.";
          package = tools.nufmt;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.nufmt.settings; [
                    [ (configPath != null) "--config ${configPath}" ]
                  ]);
            in
            "${lib.getExe hooks.nufmt.package} ${cmdArgs}";
          files = "\\.nu$";
        };
      ocp-indent =
        {
          name = "ocp-indent";
          description = "A tool to indent OCaml code.";
          package = tools.ocp-indent;
          entry = "${hooks.ocp-indent.package}/bin/ocp-indent --inplace";
          files = "\\.mli?$";
        };
      opam-lint =
        {
          name = "opam lint";
          description = "OCaml package manager configuration checker.";
          package = tools.opam;
          entry = "${hooks.opam-lint.package}/bin/opam lint";
          files = "\\.opam$";
          formatter = false;
        };
      openapi-spec-validator =
        {
          name = "openapi spec validator";
          description = "A tool to validate OpenAPI spec files";
          package = tools.openapi-spec-validator;
          entry = "${hooks.openapi-spec-validator.package}/bin/openapi-spec-validator";
          files = ".*openapi.*\\.(json|yaml|yml)$";
          formatter = false;
        };
      ormolu =
        {
          name = "ormolu";
          description = "Haskell code prettifier.";
          package = tools.ormolu;
          entry =
            let
              extensions =
                lib.escapeShellArgs (lib.concatMap (ext: [ "--ghc-opt" "-X${ext}" ]) hooks.ormolu.settings.defaultExtensions);
              cabalExtensions =
                if hooks.ormolu.settings.cabalDefaultExtensions then "--cabal-default-extensions" else "";
            in
            "${hooks.ormolu.package}/bin/ormolu --mode inplace ${extensions} ${cabalExtensions}";
          files = "\\.l?hs(-boot)?$";
        };
      oxfmt =
        {
          name = "oxfmt";
          description = "A fast formatter for JavaScript and TypeScript";
          types_or = [ "javascript" "jsx" "ts" "tsx" ];

          package = tools.oxfmt;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.oxfmt "/bin/oxfmt";
              cmdArgs =
                mkCmdArgs [
                  [ (hooks.oxfmt.settings.mode != "write") "--${hooks.oxfmt.settings.mode}" ]
                  [ (hooks.oxfmt.settings.threads != null) "--threads ${toString hooks.oxfmt.settings.threads}" ]
                  [ (hooks.oxfmt.settings.configPath != null) "--config ${builtins.toString hooks.oxfmt.settings.configPath}" ]
                ];
            in
            "${binPath} ${cmdArgs}";
        };
      oxlint =
        {
          name = "oxlint";
          description = "A fast linter for JavaScript and TypeScript";
          types_or = [ "javascript" "jsx" "ts" "tsx" ];

          package = tools.oxlint;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.oxlint "/bin/oxlint";
              pluginsDefault = [ "oxc" "unicorn" "typescript" ];
              pluginFlags = lib.concatStringsSep " " (lib.flatten [
                (map (p: "--${p}-plugin") (lib.subtractLists pluginsDefault hooks.oxlint.settings.plugins))
                (map (p: "--disable-${p}-plugin") (lib.subtractLists hooks.oxlint.settings.plugins pluginsDefault))
              ]);
              cmdArgs =
                mkCmdArgs
                  (with hooks.oxlint.settings; [
                    [ (deny != [ ]) (lib.concatMapStringsSep " " (r: "--deny ${r}") deny) ]
                    [ (warn != [ ]) (lib.concatMapStringsSep " " (r: "--warn ${r}") warn) ]
                    [ (allow != [ ]) (lib.concatMapStringsSep " " (r: "--allow ${r}") allow) ]
                    [ (plugins != pluginsDefault) pluginFlags ]
                    [ (builtins.elem "safe" fix) "--fix" ]
                    [ (builtins.elem "suggestions" fix) "--fix-suggestions" ]
                    [ (builtins.elem "dangerously" fix) "--fix-dangerously" ]
                    [ (denyWarnings) "--deny-warnings" ]
                    [ (format != "default") "--format ${format}" ]
                    [ (quiet) "--quiet" ]
                    [ (silent) "--silent" ]
                    [ (maxWarnings != null) "--max-warnings ${toString maxWarnings}" ]
                    [ (threads != null) "--threads ${toString threads}" ]
                    [ (reportUnusedDisableDirectivesSeverity != null) "--report-unused-disable-directives-severity ${reportUnusedDisableDirectivesSeverity}" ]
                    [ (typeAware) "--type-aware" ]
                    [ (typeCheck) "--type-check" ]
                    [ (disableNestedConfig) "--disable-nested-config" ]
                    [ (ignorePath != null) "--ignore-path ${builtins.toString ignorePath}" ]
                    [ (ignorePattern != [ ]) (lib.concatMapStringsSep " " (p: "--ignore-pattern ${p}") ignorePattern) ]
                    [ (noIgnore) "--no-ignore" ]
                    [ (tsconfig != null) "--tsconfig ${builtins.toString tsconfig}" ]
                    [ (configPath != null) "--config ${builtins.toString configPath}" ]
                  ]);
            in
            "${binPath} ${cmdArgs}";
        };
      panache-format =
        {
          name = "panache-format";
          description = "Format Quarto, Pandoc, and Markdown files with panache.";
          package = tools.panache;
          entry = "${hooks.panache-format.package}/bin/panache format --force-exclude";
          files = "\\.(qmd|Rmd|md|markdown|mdown|mkd)$";
        };
      panache-lint =
        {
          name = "panache-lint";
          description = "Lint Quarto, Pandoc, and Markdown files with panache.";
          package = tools.panache;
          entry = "${hooks.panache-lint.package}/bin/panache lint --force-exclude";
          files = "\\.(qmd|Rmd|md|markdown|mdown|mkd)$";
          formatter = false;
        };
      php-cs-fixer =
        {
          name = "php-cs-fixer";
          description = "Lint PHP files.";

          package = tools.php-cs-fixer;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.php-cs-fixer "/bin/php-cs-fixer";
            in
            "${binPath} fix";
          types = [ "php" ];
        };
      phpcbf =
        {
          name = "phpcbf";
          description = "Lint PHP files.";

          package = tools.phpcbf;
          entry = migrateBinPathToPackage hooks.phpcbf "/bin/phpcbf";
          types = [ "php" ];
        };
      phpcs =
        {
          name = "phpcs";
          description = "Lint PHP files.";

          package = tools.phpcs;
          entry = migrateBinPathToPackage hooks.phpcs "/bin/phpcs";
          types = [ "php" ];
          formatter = false;
        };
      phpstan =
        {
          name = "phpstan";
          description = "Static Analysis of PHP files.";

          package = tools.phpstan;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.phpstan "/bin/phpstan";
            in
            "${binPath} analyse";
          types = [ "php" ];
          formatter = false;
        };
      poetry-check = {
        name = "poetry check";
        description = "Check the Poetry config for errors";
        package = tools.poetry;
        entry = "${hooks.poetry-check.package}/bin/poetry check";
        files = "^(poetry\\.lock$|pyproject\\.toml)$";
        pass_filenames = false;
        formatter = false;
      };
      poetry-lock = {
        name = "poetry lock";
        description = "Update the Poetry lock file";
        package = tools.poetry;
        entry = "${hooks.poetry-lock.package}/bin/poetry lock";
        files = "^(poetry\\.lock$|pyproject\\.toml)$";
        pass_filenames = false;
      };
      pre-commit-hook-ensure-sops = {
        name = "pre-commit-hook-ensure-sops";
        package = tools.pre-commit-hook-ensure-sops;
        entry = "${hooks.pre-commit-hook-ensure-sops.package}/bin/pre-commit-hook-ensure-sops";
        files = "^secrets";
        formatter = false;
      };
      # See all CLI flags for prettier [here](https://prettier.io/docs/en/cli.html).
      # See all options for prettier [here](https://prettier.io/docs/en/options.html).
      prettier =
        {
          name = "prettier";
          description = "Opinionated multi-language code formatter.";
          types = [ "text" ];

          package = tools.prettier;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.prettier "/bin/prettier";
              cmdArgs =
                mkCmdArgs
                  (with hooks.prettier.settings; [
                    [ (allow-parens != "always") "--allow-parens ${allow-parens}" ]
                    [ bracket-same-line "--bracket-same-line" ]
                    [ cache "--cache" ]
                    [ (cache-location != "./node_modules/.cache/prettier/.prettier-cache") "--cache-location ${cache-location}" ]
                    [ (cache-strategy != null) "--cache-strategy ${cache-strategy}" ]
                    [ check "--check" ]
                    [ (!color) "--no-color" ]
                    [ (configPath != "") "--config ${configPath}" ]
                    [ (config-precedence != "cli-override") "--config-precedence ${config-precedence}" ]
                    [ (embedded-language-formatting != "auto") "--embedded-language-formatting ${embedded-language-formatting}" ]
                    [ (end-of-line != "lf") "--end-of-line ${end-of-line}" ]
                    [ (html-whitespace-sensitivity != "css") "--html-whitespace-sensitivity ${html-whitespace-sensitivity}" ]
                    [ (ignore-path != [ ]) "--ignore-path ${lib.escapeShellArgs ignore-path}" ]
                    [ ignore-unknown "--ignore-unknown" ]
                    [ insert-pragma "--insert-pragma" ]
                    [ jsx-single-quote "--jsx-single-quote" ]
                    [ list-different "--list-different" ]
                    [ (log-level != "log") "--log-level ${log-level}" ]
                    [ no-bracket-spacing "--no-bracket-spacing" ]
                    [ no-config "--no-config" ]
                    [ no-editorconfig "--no-editorconfig" ]
                    [ no-error-on-unmatched-pattern "--no-error-on-unmatched-pattern" ]
                    [ no-semi "--no-semi" ]
                    [ (parser != "") "--parser ${parser}" ]
                    [ (print-width != 80) "--print-width ${toString print-width}" ]
                    [ (prose-wrap != "preserve") "--prose-wrap ${prose-wrap}" ]
                    [ (plugins != [ ]) "--plugin ${lib.strings.concatStringsSep " --plugin " plugins}" ]
                    [ (quote-props != "as-needed") "--quote-props ${quote-props}" ]
                    [ require-pragma "--require-pragma" ]
                    [ single-attribute-per-line "--single-attribute-per-line" ]
                    [ single-quote "--single-quote" ]
                    [ (tab-width != 2) "--tab-width ${toString tab-width}" ]
                    [ (trailing-comma != "all") "--trailing-comma ${trailing-comma}" ]
                    [ use-tabs "--use-tabs" ]
                    [ vue-indent-script-and-style "--vue-indent-script-and-style" ]
                    [ with-node-modules "--with-node-modules" ]
                    [ write "--write" ]
                  ]);
            in
            "${binPath} ${cmdArgs}";
        };
      pretty-format-json =
        {
          name = "pretty-format-json";
          description = "Formats JSON files.";
          package = tools.pre-commit-hooks;
          entry =
            let
              binPath = "${hooks.pretty-format-json.package}/bin/pretty-format-json";
              cmdArgs = mkCmdArgs (with hooks.pretty-format-json.settings; [
                [ autofix "--autofix" ]
                [ (indent != null) "--indent ${toString indent}" ]
                [ no-ensure-ascii "--no-ensure-ascii" ]
                [ no-sort-keys "--no-sort-keys" ]
                [ (top-keys != [ ]) "--top-keys ${lib.strings.concatStringsSep "," top-keys}" ]
              ]);
            in
            "${binPath} ${cmdArgs}";
          types = [ "json" ];
        };
      proselint =
        {
          name = "proselint";
          description = "A linter for prose.";
          types = [ "text" ];
          package = tools.proselint;
          entry =
            let
              configFile = builtins.toFile "proselint-config.json" "${hooks.proselint.settings.config}";
              cmdArgs =
                mkCmdArgs
                  (with hooks.proselint.settings; [
                    [ (configPath != "") " --config ${configPath}" ]
                    [ (config != "" && configPath == "") " --config ${configFile}" ]
                  ]);
            in
            "${hooks.proselint.package}/bin/proselint${cmdArgs} ${hooks.proselint.settings.flags}";
          formatter = false;
        };
      promtool-rules =
        {
          name = "promtool-rules";
          description = "Validate Prometheus recording and alerting rules.";
          package = tools.promtool;
          entry = "${hooks.promtool-rules.package}/bin/promtool check rules";
          types = [ "yaml" ];
          formatter = false;
        };
      psalm =
        {
          name = "psalm";
          description = "Static Analysis of PHP files.";

          package = tools.psalm;
          entry = migrateBinPathToPackage hooks.psalm "/bin/psalm";
          types = [ "php" ];
        };
      purs-tidy =
        {
          name = "purs-tidy";
          description = "Format purescript files.";
          package = tools.purs-tidy;
          entry = "${hooks.purs-tidy.package}/bin/purs-tidy format-in-place";
          files = "\\.purs$";
        };
      pylint =
        {
          name = "pylint";
          description = "Lint Python files.";

          package = tools.pylint;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.pylint "/bin/pylint";
              cmdArgs =
                mkCmdArgs
                  (with hooks.pylint.settings; [
                    [ reports "-ry" ]
                    [ (! score) "-sn" ]
                  ]);
            in
            "${binPath} ${cmdArgs}";
          types = [ "python" ];
          formatter = false;
        };
      pyright =
        {
          name = "pyright";
          description = "Static type checker for Python";

          package = tools.pyright;
          entry = migrateBinPathToPackage hooks.pyright "/bin/pyright";
          files = "\\.py$";
          formatter = false;
        };
      python-debug-statements =
        {
          name = "python-debug-statements";
          description = "Check for debugger imports and py37+ `breakpoint()` calls in python source.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.python-debug-statements.package}/bin/debug-statement-hook";
          types = [ "python" ];
          formatter = false;
        };
      pyupgrade =
        {
          name = "pyupgrade";
          description = "Automatically upgrade syntax for newer versions.";

          package = tools.pyupgrade;
          entry = migrateBinPathToPackage hooks.pyupgrade "/bin/pyupgrade";
          types = [ "python" ];
        };
      regal =
        {
          name = "regal";
          description = "A linter for Rego policies";
          package = tools.regal;
          entry = "${hooks.regal.package}/bin/regal lint ${hooks.regal.settings.flags}";
          files = "\\.rego$";
          pass_filenames = true;
        };
      reuse =
        {
          name = "reuse";
          description = "reuse is a tool for compliance with the REUSE recommendations.";
          package = tools.reuse;
          entry = "${hooks.reuse.package}/bin/reuse lint ${hooks.reuse.settings.flags}";
          types = [ "file" ];
          pass_filenames = false;
        };
      revive =
        {
          name = "revive";
          description = "A linter for Go source code.";
          package = tools.revive;
          entry =
            let
              cmdArgs =
                mkCmdArgs [
                  [ true "-set_exit_status" ]
                  [ (hooks.revive.settings.configPath != "") "-config ${hooks.revive.settings.configPath}" ]
                ];
              # revive works with both files and directories; however some lints
              # may fail (e.g. package-comment) if they run on an individual file
              # rather than a package/directory scope; given this let's get the
              # directories from each individual file.
              script = pkgs.writeShellScript "precommit-revive" ''
                set -e
                for dir in $(echo "$@" | xargs -n1 dirname | sort -u); do
                  ${hooks.revive.package}/bin/revive ${cmdArgs} ./"$dir"
                done
              '';
            in
            builtins.toString script;
          files = "\\.go$";
          # to avoid multiple invocations of the same directory input, provide
          # all file names in a single run.
          require_serial = true;
          formatter = false;
        };
      ripsecrets =
        {
          name = "ripsecrets";
          description = "Prevent committing secret keys into your source code";
          package = tools.ripsecrets;
          entry =
            let
              cmdArgs = mkCmdArgs (
                with hooks.ripsecrets.settings; [
                  [ true "--strict-ignore" ]
                  [
                    (additionalPatterns != [ ])
                    "--additional-pattern ${lib.strings.concatStringsSep " --additional-pattern " additionalPatterns}"
                  ]
                ]
              );
            in
            "${hooks.ripsecrets.package}/bin/ripsecrets ${cmdArgs}";
          types = [ "text" ];
          formatter = false;
        };
      rome =
        {
          name = "rome-deprecated";
          description = "";
          types_or = [ "javascript" "jsx" "ts" "tsx" "json" ];
          package = tools.biome;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.rome "/bin/biome";
              cmdArgs =
                mkCmdArgs [
                  [ (hooks.rome.settings.write) "--apply" ]
                  [ (hooks.rome.settings.configPath != "") "--config-path ${hooks.rome.settings.configPath}" ]
                ];
            in
            "${binPath} check ${cmdArgs}";
        };
      ruff =
        {
          name = "ruff";
          description = "An extremely fast Python linter, written in Rust.";
          package = tools.ruff;
          entry = "${hooks.ruff.package}/bin/ruff check --fix";
          types = [ "python" ];
        };
      ruff-format =
        {
          name = "ruff-format";
          description = "An extremely fast Python code formatter, written in Rust.";
          package = tools.ruff;
          entry = "${hooks.ruff.package}/bin/ruff format";
          types = [ "python" ];
        };
      rumdl =
        let
          cmdArgs =
            mkCmdArgs
              (with hooks.rumdl.settings; [
                [ (configuration != { }) " --config ${toml.generate ".rumdl.toml" configuration}" ]
              ]);
        in

        {
          name = "rumdl";
          description = "Style checker and linter for rumdl files.";
          package = tools.rumdl;
          entry = "${hooks.rumdl.package}/bin/rumdl check ${cmdArgs}";
          files = "\\.md$";
          require_serial = true;
        };
      rustfmt =
        let
          mkAdditionalArgs = args: lib.optionalString (args != "") " -- ${args}";

          inherit (hooks.rustfmt) packageOverrides;
          wrapper = pkgs.symlinkJoin {
            name = "rustfmt-wrapped";
            paths = [ packageOverrides.rustfmt ];
            nativeBuildInputs = [ pkgs.makeWrapper ];
            postBuild = ''
              wrapProgram $out/bin/cargo-fmt \
              --prefix PATH : ${lib.makeBinPath (builtins.attrValues packageOverrides)}
            '';
          };
        in
        {
          name = "rustfmt";
          description = "Format Rust code.";
          package = wrapper;
          packageOverrides = { inherit (tools) cargo rustfmt; };
          entry =
            let
              inherit (hooks) rustfmt;
              inherit (rustfmt) settings;
              cargoArgs = lib.cli.toCommandLineShellGNU { } {
                inherit (settings) all package verbose manifest-path;
              };
              rustfmtArgs = lib.cli.toCommandLineShellGNU { } {
                inherit (settings) check emit config-path color files-with-diff config verbose;
              };
            in
            "${rustfmt.package}/bin/cargo-fmt fmt ${cargoArgs}${mkAdditionalArgs rustfmtArgs}";
          files = "\\.rs$";
          pass_filenames = false;
        };
      selene = {
        name = "selene";
        description = "A blazing-fast modern Lua linter written in Rust.";
        types = [ "lua" ];
        package = tools.selene;
        entry = "${hooks.selene.package}/bin/selene";
        args = [ "--no-summary" ];
        formatter = false;
      };
      shellcheck =
        {
          name = "shellcheck";
          description = "Format shell files.";
          types = [ "shell" ];
          package = tools.shellcheck;
          entry = "${hooks.shellcheck.package}/bin/shellcheck";
          formatter = false;
        };
      shfmt =
        {
          name = "shfmt";
          description = "Format shell files.";
          types = [ "shell" ];
          package = tools.shfmt;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.shfmt.settings; [
                    [ (language-dialect != null) "-ln ${language-dialect}" ]
                    [ simplify "-s" ]
                    [ (indent != null) "-i ${builtins.toString indent}" ]
                    [ binary-next-line "-bn" ]
                    [ case-indent "-ci" ]
                    [ space-redirects "-sr" ]
                    [ keep-padding "-kp" ]
                    [ func-next-line "-fn" ]
                  ]);
            in
            "${hooks.shfmt.package}/bin/shfmt -w -l ${cmdArgs}";
        };
      single-quoted-strings =
        {
          name = "single-quoted-strings";
          description = "Replace double quoted strings with single quoted strings.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.single-quoted-strings.package}/bin/double-quote-string-fixer";
          types = [ "python" ];
        };
      sort-file-contents =
        {
          name = "sort-file-contents";
          description = "Sort the lines in specified files (defaults to alphabetical).";
          types = [ "text" ];
          package = tools.pre-commit-hooks;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.sort-file-contents.settings;
                  [
                    [ ignore-case "--ignore-case" ]
                    [ unique "--unique" ]
                  ]);
            in
            "${hooks.sort-file-contents.package}/bin/file-contents-sorter ${cmdArgs}";
        };
      sort-requirements-txt =
        {
          name = "sort-requirements.txt";
          description = "Sort requirements in requirements.txt and constraints.txt files.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.sort-requirements-txt.package}/bin/requirements-txt-fixer";
          files = "\\.*(requirements|constraints)\\.*\\.txt$";
        };
      sort-simple-yaml =
        {
          name = "sort-simple-yaml";
          description = "Sort simple YAML files which consist only of top-level keys, preserving comments and blocks.";
          package = tools.pre-commit-hooks;
          entry = "${hooks.sort-simple-yaml.package}/bin/sort-simple-yaml";
          files = "(\\.yaml$)|(\\.yml$)";
        };
      sqlfluff =
        {
          name = "sqlfluff";
          description = "SQL linter and formatter";
          package = tools.sqlfluff;
          entry =
            let
              cmdArgs = mkCmdArgs [
                [ (hooks.sqlfluff.settings.configPath != null) "--config ${hooks.sqlfluff.settings.configPath}" ]
                [ (hooks.sqlfluff.settings.dialect != null) "--dialect ${hooks.sqlfluff.settings.dialect}" ]
                [ (hooks.sqlfluff.settings.excludeRules != [ ]) "--exclude-rules ${lib.strings.concatStringsSep "," hooks.sqlfluff.settings.excludeRules}" ]
                [ hooks.sqlfluff.settings.ignoreLocalConfig "--ignore-local-config" ]
                [ (hooks.sqlfluff.settings.rules != [ ]) "--rules ${lib.strings.concatStringsSep "," hooks.sqlfluff.settings.rules}" ]
                [ (hooks.sqlfluff.settings.processes != null) "--processes ${toString hooks.sqlfluff.settings.processes}" ]
                [ (hooks.sqlfluff.settings.format != "human") "--format ${hooks.sqlfluff.settings.format}" ]
              ];
            in
            builtins.concatStringsSep " " (
              [
                (lib.getExe hooks.sqlfluff.package)
                "lint"
                cmdArgs
              ] ++ lib.optional (hooks.sqlfluff.settings.path != null) hooks.sqlfluff.settings.path
            );
          types = [ "sql" ];
          pass_filenames = hooks.sqlfluff.settings.path == null;
        };
      staticcheck =
        {
          name = "staticcheck";
          description = "State of the art linter for the Go programming language";
          package = tools.go-tools;
          # staticheck works with directories.
          entry =
            let
              script = pkgs.writeShellScript "precommit-staticcheck" ''
                err=0
                for dir in $(echo "$@" | xargs -n1 dirname | sort -u); do
                  ${hooks.staticcheck.package}/bin/staticcheck ./"$dir"
                  code="$?"
                  if [[ "$err" -eq 0 ]]; then
                     err="$code"
                  fi
                done
                exit $err
              '';
            in
            builtins.toString script;
          files = "\\.go$";
          # to avoid multiple invocations of the same directory input, provide
          # all file names in a single run.
          require_serial = true;
          formatter = false;
        };
      statix =
        {
          name = "statix";
          description = "Lints and suggestions for the Nix programming language.";
          package = tools.statix;
          entry =
            let
              inherit (hooks.statix) package settings;
              optionFormat = optionName: {
                option = "--${optionName}";
                sep = null;
                explicitBool = false;
              };
              options = lib.cli.toCommandLine
                optionFormat
                settings;
            in
            "${package}/bin/statix check ${toString options}";
          files = "\\.nix$";
          pass_filenames = false;
        };
      stylish-haskell =
        {
          name = "stylish-haskell";
          description = "A simple Haskell code prettifier";
          package = tools.stylish-haskell;
          entry = "${hooks.stylish-haskell.package}/bin/stylish-haskell --inplace";
          files = "\\.l?hs(-boot)?$";
        };
      stylua =
        let
          settings = lib.filterAttrsRecursive (_: v: v != { })
            (lib.filterAttrsRecursive (_: v: v != null) hooks.stylua.settings);
          configFile = toml.generate "stylua.toml" settings;
          cmdArgs =
            mkCmdArgs [
              [ (settings != { }) "--config-path ${configFile}" ]
              [ true "--respect-ignores" ]
            ];
        in
        {
          name = "stylua";
          description = "An Opinionated Lua Code Formatter.";
          types = [ "file" "lua" ];
          package = tools.stylua;
          entry = "${hooks.stylua.package}/bin/stylua ${cmdArgs}";
        };
      tagref =
        {
          name = "tagref";
          description = ''
            Have tagref check all references and tags.
          '';
          package = tools.tagref;
          entry = "${hooks.tagref.package}/bin/tagref";
          types = [ "text" ];
          pass_filenames = false;
          formatter = false;
        };
      taplo =
        {
          name = "taplo";
          description = "Format TOML files with taplo fmt";
          package = tools.taplo;
          entry = "${hooks.taplo.package}/bin/taplo fmt";
          types = [ "toml" ];
        };
      terraform-format =
        {
          name = "terraform-format";
          description = "Format Terraform (`.tf`) files.";
          package = tools.opentofu;
          entry = "${lib.getExe hooks.terraform-format.package} fmt";
          files = "\\.tf$";
        };
      terraform-validate =
        {
          name = "terraform-validate";
          description = "Validates terraform configuration files (`.tf`).";
          package = tools.opentofu;
          entry =
            let
              terraform-validate = pkgs.writeScriptBin "terraform-validate" ''
                #!/usr/bin/env bash
                set -x
                for arg in "$@"; do
                  dirname "$arg"
                done \
                  | sort \
                  | uniq \
                  | while read dir; do
                      ${lib.getExe hooks.terraform-validate.package} -chdir="$dir" init -backend=false
                      ${lib.getExe hooks.terraform-validate.package} -chdir="$dir" validate
                    done
              '';
            in
            "${terraform-validate}/bin/terraform-validate";
          files = "\\.(tf(vars)?|terraform\\.lock\\.hcl)$";
          excludes = [ "\\.terraform/.*$" ];
          require_serial = true;
          formatter = false;
        };
      tflint =
        {
          name = "tflint";
          description = "A Pluggable Terraform Linter.";
          package = tools.tflint;
          entry = "${hooks.tflint.package}/bin/tflint";
          files = "\\.tf$";
        };
      topiary =
        {
          name = "topiary";
          description = "A universal formatter engine within the Tree-sitter ecosystem, with support for many languages.";
          package = tools.topiary;
          entry =
            let
              topiary-inplace = pkgs.writeShellApplication {
                name = "topiary-inplace";
                text = ''
                  for file; do
                    ${hooks.topiary.package}/bin/topiary --in-place --input-file "$file"
                  done
                '';
              };
            in
            "${topiary-inplace}/bin/topiary-inplace";
          files = "(\\.json$)|(\\.toml$)|(\\.mli?$)";
        };
      treefmt =
        let
          inherit (hooks.treefmt) packageOverrides settings;
          wrapper =
            pkgs.writeShellApplication {
              name = "treefmt";
              runtimeInputs = [
                packageOverrides.treefmt
              ] ++ settings.formatters;

              text =
                ''
                  exec treefmt "$@"
                '';
            };
        in
        {
          name = "treefmt";
          description = "One CLI to format the code tree.";
          types = [ "file" ];
          pass_filenames = true;
          package = wrapper;
          packageOverrides = { treefmt = tools.treefmt; };
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.treefmt.settings; [
                    [ fail-on-change "--fail-on-change" ]
                    [ no-cache "--no-cache" ]
                  ]);
            in
            "${hooks.treefmt.package}/bin/treefmt ${cmdArgs}";
        };
      trim-trailing-whitespace =
        {
          name = "trim-trailing-whitespace";
          description = "Trim trailing whitespace.";
          types = [ "text" ];
          stages = [ "pre-commit" "pre-push" "manual" ];
          package = tools.pre-commit-hooks;
          entry = "${hooks.trim-trailing-whitespace.package}/bin/trailing-whitespace-fixer";
        };
      trufflehog =
        {
          name = "trufflehog";
          description = "Secrets scanner";
          entry =
            let
              script = pkgs.writeShellScript "precommit-trufflehog" ''
                set -e
                ${hooks.trufflehog.package}/bin/trufflehog git "file://$(git rev-parse --show-toplevel)" --since-commit HEAD --only-verified --fail
              '';
            in
            builtins.toString script;
          package = tools.trufflehog;

          # trufflehog expects to run across the whole repo, not particular files
          pass_filenames = false;
          formatter = false;
        };
      ty =
        {
          name = "ty";
          description = "An extremely fast Python type checker, written in Rust.";
          types_or = [ "python" "pyi" ];

          package = tools.ty;
          entry =
            let
              binPath = migrateBinPathToPackage hooks.ty "/bin/ty";
              cmdArgs =
                mkCmdArgs
                  (with hooks.ty.settings; [
                    [ fix "--fix" ]
                    [ addIgnore "--add-ignore" ]
                    [ (error != [ ]) (lib.concatMapStringsSep " " (r: "--error ${r}") error) ]
                    [ (warn != [ ]) (lib.concatMapStringsSep " " (r: "--warn ${r}") warn) ]
                    [ (ignore != [ ]) (lib.concatMapStringsSep " " (r: "--ignore ${r}") ignore) ]
                    [ errorOnWarning "--error-on-warning" ]
                    [ exitZero "--exit-zero" ]
                    [ (project != null) "--project ${project}" ]
                    [ (python != null) "--python ${python}" ]
                    [ (pythonVersion != null) "--python-version ${pythonVersion}" ]
                    [ (pythonPlatform != null) "--python-platform ${pythonPlatform}" ]
                    [ (typeshed != null) "--typeshed ${typeshed}" ]
                    [ (extraSearchPath != [ ]) (lib.concatMapStringsSep " " (p: "--extra-search-path ${p}") extraSearchPath) ]
                    [ (exclude != [ ]) (lib.concatMapStringsSep " " (p: "--exclude ${p}") exclude) ]
                    [ (respectIgnoreFiles == true) "--respect-ignore-files" ]
                    [ (respectIgnoreFiles == false) "--no-respect-ignore-files" ]
                    [ (forceExclude == true) "--force-exclude" ]
                    [ (forceExclude == false) "--no-force-exclude" ]
                    [ (outputFormat != null) "--output-format ${outputFormat}" ]
                    [ (color != null) "--color ${color}" ]
                    [ noProgress "--no-progress" ]
                    [ (verbosity == "silent") "--quiet --quiet" ]
                    [ (verbosity == "quiet") "--quiet" ]
                    [ (verbosity == "verbose") "--verbose" ]
                    [ (verbosity == "more-verbose") "--verbose --verbose" ]
                    [ (verbosity == "most-verbose") "--verbose --verbose --verbose" ]
                    [ (configFile != null) "--config-file ${configFile}" ]
                  ]);
            in
            "${binPath} check ${cmdArgs} ${hooks.ty.settings.flags}";
        };
      typos =
        {
          name = "typos";
          description = "Source code spell checker";
          package = tools.typos;
          entry =
            let
              inherit (hooks.typos.settings) config exclude;
              configFile = toml.generate "typos-config.toml" config;
              excludeFlags = lib.concatStringsSep " "
                (lib.map (glob: "--exclude '${glob}'") exclude);
              cmdArgs =
                mkCmdArgs
                  (with hooks.typos.settings; [
                    [ binary "--binary" ]
                    [ (color != "auto") "--color ${color}" ]
                    [ (config != { }) "--config ${configFile}" ]
                    [ (configPath != "" && config == { }) "--config ${configPath}" ]
                    [ diff "--diff" ]
                    [ (exclude != [ ]) excludeFlags ]
                    [ force-exclude "--force-exclude" ]
                    [ (format != "long") "--format ${format}" ]
                    [ hidden "--hidden" ]
                    [ (locale != "en") "--locale ${locale}" ]
                    [ no-check-filenames "--no-check-filenames" ]
                    [ no-check-files "--no-check-files" ]
                    [ no-unicode "--no-unicode" ]
                    [ quiet "--quiet" ]
                    [ verbose "--verbose" ]
                    [ (write && !diff) "--write-changes" ]
                  ]);
            in
            "${hooks.typos.package}/bin/typos ${cmdArgs}";
          settings.config.default.extend-words = lib.mkIf
            (hooks.typos.settings.ignored-words != [ ])
            (lib.genAttrs hooks.typos.settings.ignored-words lib.id);
          types = [ "text" ];
        };
      typstyle = {
        name = "typstyle";
        description = "Beautiful and reliable typst code formatter";
        package = tools.typstyle;
        entry = "${hooks.typstyle.package}/bin/typstyle -i";
        files = "\\.typ$";
      };
      uv-check = {
        name = "uv check";
        description = "Check if uv's lockfile is up-to-date.";
        package = tools.uv;
        entry = "${hooks.uv-check.package}/bin/uv lock --check";
        files = "^(uv\\.lock$|pyproject\\.toml)$";
        pass_filenames = false;
        formatter = false;
      };
      uv-lock = {
        name = "uv lock";
        description = "Update uv's lockfile.";
        package = tools.uv;
        entry = "${hooks.uv-lock.package}/bin/uv lock";
        files = "^(uv\\.lock$|pyproject\\.toml)$";
        pass_filenames = false;
      };
      uv-export = {
        name = "uv export";
        description = "Export uv's lockfile.";
        package = tools.uv;
        files = "^(uv\\.lock$|pyproject\\.toml)$";
        pass_filenames = false;
        entry =
          let
            cmdArgs =
              mkCmdArgs
                (with hooks.uv-export.settings; [
                  [ (format != "requirements") " --format ${format} --output-file ${format}" ]
                  [ locked " --locked" ]
                ]);
          in
          "${hooks.uv-export.package}/bin/uv export${cmdArgs} ${hooks.uv-export.settings.flags}";
      };
      vale = {
        name = "vale";
        description = "A markup-aware linter for prose built with speed and extensibility in mind.";
        package = tools.vale;
        entry =
          let
            # TODO: was .vale.ini, threw error in Nix
            configFile = builtins.toFile "vale.ini" "${hooks.vale.settings.configuration}";
            cmdArgs =
              mkCmdArgs
                (with hooks.vale.settings; [
                  [ (configPath != "") " --config ${configPath}" ]
                  [ (configuration != "" && configPath == "") " --config ${configFile}" ]
                ]);
          in
          "${hooks.vale.package}/bin/vale${cmdArgs} ${hooks.vale.settings.flags}";
        types = [ "text" ];
        formatter = false;
      };
      woodpecker-cli-lint = {
        name = "woodpecker-cli-lint";
        description = "Command line client for the Woodpecker Continuous Integration server (lint only).";
        package = tools.woodpecker-cli;
        entry =
          let
            cmdArgs = mkCmdArgs (with hooks.woodpecker-cli-lint.settings; [
              [ (workflowPath != "") workflowPath ]
              # this check depends on the internet connection, without it
              # the lint is lightning-fast
              [ true "--disable-update-check" ]
              [ strict "--strict" ]
              [ (pluginsPrivileged != "") "--plugins-privileged=${pluginsPrivileged}" ]
              [ (pluginsTrustedClone != "") "--plugins-trusted-clone=${pluginsTrustedClone}" ]
            ]);
          in
          "${lib.getExe hooks.woodpecker-cli-lint.package} lint ${cmdArgs}";
        types = [ "file" "yaml" ];
        formatter = false;
      };
      yamlfmt =
        {
          name = "yamlfmt";
          description = "Formatter for YAML files.";
          types = [ "file" "yaml" ];
          package = tools.yamlfmt;
          entry =
            let
              cmdArgs =
                mkCmdArgs
                  (with hooks.yamlfmt.settings; [
                    # Exit with non-zero status if the file is not formatted
                    [ lint-only "-lint" ]
                    # Do not print the diff
                    [ lint-only "-quiet" ]
                    # See https://github.com/google/yamlfmt/blob/main/docs/config-file.md#config-file-discovery
                    [ (configPath != "") "-conf ${configPath}" ]
                  ]);
            in
            "${hooks.yamlfmt.package}/bin/yamlfmt ${cmdArgs}";
        };
      yamllint =
        {
          name = "yamllint";
          description = "Linter for YAML files.";
          types = [ "file" "yaml" ];
          package = tools.yamllint;
          entry =
            let
              configFile = builtins.toFile "yamllint.yaml" "${hooks.yamllint.settings.configuration}";
              cmdArgs =
                mkCmdArgs
                  (with hooks.yamllint.settings; [
                    # Prioritize multiline configuration over serialized configuration and configuration file
                    [ (configuration != "") "--config-file ${configFile}" ]
                    [ (configData != "" && configuration == "") "--config-data \"${configData}\"" ]
                    [ (configPath != "" && configData == "" && configuration == "" && preset == "default") "--config-file ${configPath}" ]
                    [ (format != "auto") "--format ${format}" ]
                    [ (preset != "default" && configuration == "") "--config-data ${preset}" ]
                    [ strict "--strict" ]
                  ]);
            in
            "${hooks.yamllint.package}/bin/yamllint ${cmdArgs}";
          formatter = false;
        };
      zizmor = {
        name = "zizmor";
        description = "Static analysis for GitHub Actions";
        files = "^.github/workflows/";
        types = [ "yaml" ];
        package = tools.zizmor;
        entry = "${hooks.zizmor.package}/bin/zizmor";
        formatter = false;
      };
      zprint =
        {
          name = "zprint";
          description = "Beautifully format Clojure and Clojurescript source code and s-expressions.";
          package = tools.zprint;
          entry = "${hooks.zprint.package}/bin/zprint '{:search-config? true}' -w";
          types_or = [ "clojure" "clojurescript" "edn" ];
        };

    };
}
