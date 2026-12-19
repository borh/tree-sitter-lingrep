{
  description = "tree-sitter-lingrep: Grammar for lingrep patterns";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";

    git-hooks-nix = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.git-hooks-nix.flakeModule
      ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      perSystem =
        {
          config,
          self',
          pkgs,
          ...
        }:
        let
          # The WASI SDK downloaded by tree-sitter needs libtinfo on Linux.
          wasmEnvironment = pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
            export LD_LIBRARY_PATH="${
              pkgs.lib.makeLibraryPath [ pkgs.ncurses ]
            }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
          '';
          development-packages = [
            pkgs.bashInteractive
            pkgs.nodejs
            pkgs.git
            pkgs.tree-sitter
          ];
        in
        {
          formatter = pkgs.nixfmt;
          pre-commit.settings.hooks = {
            nixfmt.enable = true;
            flake-checker.enable = true;
            grammar-abi = {
              enable = true;
              name = "grammar ABI";
              entry = "${pkgs.gnugrep}/bin/grep -q '#define LANGUAGE_VERSION 15' src/parser.c";
              files = "^src/parser\\.c$";
              pass_filenames = false;
            };
          };

          devShells = {
            default = pkgs.mkShell {
              nativeBuildInputs =
                development-packages
                ++ [
                  pkgs.cargo
                  pkgs.rustc
                  pkgs.rustfmt
                ]
                ++ pkgs.lib.optional pkgs.stdenv.isLinux pkgs.mold;
              shellHook = ''
                ${wasmEnvironment}
                ${config.pre-commit.installationScript}
                # Resetting tty settings prevents issues after exiting the shell
                ${pkgs.coreutils}/bin/stty sane
                # Set up shell and prompt
                export SHELL=${pkgs.bashInteractive}/bin/bash
                export PS1='(direnv) \[\e[34m\]\w\[\e[0m\] $(if [[ $? == 0 ]]; then echo -e "\[\e[32m\]"; else echo -e "\[\e[31m\]"; fi)#\[\e[0m\] '
                eval "$(direnv hook bash)"
                export PATH=${self'.packages.build-ts}/bin/:$PATH
              '';
            };
          };

          packages.build-ts = pkgs.writeShellApplication {
            name = "build-ts";
            runtimeInputs = development-packages;
            text = ''
              ${wasmEnvironment}
              tree-sitter generate --abi=15 --report-states-for-rule '-' grammar.js
              tree-sitter generate --abi=15 grammar.js
              tree-sitter test
              tree-sitter build --wasm
              tree-sitter playground -q
            '';
          };
          checks =
            let
              webRuntime = pkgs.fetchurl {
                url = "https://registry.npmjs.org/web-tree-sitter/-/web-tree-sitter-0.26.11.tgz";
                hash = "sha512-Q5Dm3YTIXSXuH6FxX6RuzX2Qwpc4DPGiYMU87Wg5Z8OIStiQFiUex4zMDc0vBTw78EphaYJacncJghCHzbZptg==";
              };
              grammarCheck =
                name: script:
                pkgs.runCommand "tree-sitter-lingrep-${name}"
                  {
                    nativeBuildInputs = [
                      pkgs.tree-sitter
                      pkgs.nodejs
                      pkgs.stdenv.cc
                    ];
                  }
                  ''
                    export HOME=$TMPDIR XDG_CACHE_HOME=$TMPDIR/cache TREE_SITTER_LIBDIR=$TMPDIR/lib
                    cp -r ${./.} grammar
                    chmod -R u+w grammar
                    cd grammar
                    ${script}
                    touch $out
                  '';
            in
            {
              rust = pkgs.rustPlatform.buildRustPackage {
                pname = "tree-sitter-lingrep";
                version = "0.1.0";
                src = ./.;
                cargoLock.lockFile = ./Cargo.lock;
              };
              generated = grammarCheck "generated" ''
                cp -r src $TMPDIR/committed-src
                tree-sitter generate --abi=15
                diff -r $TMPDIR/committed-src src
              '';
              corpus = grammarCheck "corpus" ''
                tree-sitter test --show-fields
                tree-sitter fuzz --iterations 25 --edits 5
                node scripts/check-corpus-fields.mjs
              '';
              queries = grammarCheck "queries" ''
                for query in queries/lingrep/*.scm; do
                  tree-sitter query "$query" test/highlight/keywords.lx > /dev/null
                done
              '';
              highlights = grammarCheck "highlights" ''
                tar -xzf ${webRuntime}
                node scripts/check-highlights.mjs "$PWD/package/web-tree-sitter.js"
              '';
            };

          packages.tree-sitter-lingrep = pkgs.tree-sitter.buildGrammar {
            language = "lingrep";
            version = "0.1.0";
            src = ./.;
          };
        };
    };
}
