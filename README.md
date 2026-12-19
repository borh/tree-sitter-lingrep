# tree-sitter-lingrep

The LX parser supplies the concrete syntax tree used by the Lingrep compiler,
formatter and editor. The grammar recognizes syntax and keeps recovery local.
Lingrep resolves references, validates schemas and checks operator semantics.

## Development

Run these commands in the Nix development shell.

    tree-sitter generate --abi=15
    tree-sitter test
    tree-sitter build --wasm
    cargo test --locked
    nix flake check

Add one corpus case per rejection and assert fields on successful trees.
Use a binding test for recovery when later declarations must survive an edit.
Inspect the tree with `tree-sitter parse file.lx`. After changing a field, check
the queries, Rust lowerer and browser navigation against the new structure.
Repeated member fields exclude comments even when comments appear inside sets.

Commit the generated sources and WASM with the grammar. Publish the grammar
revision before changing Lingrep's Cargo pin. Refresh its editor assets and
update its lowerer and syntax reference together. The detailed release steps
live in Lingrep's [co-development guide](https://github.com/borh/lingrep/blob/main/docs/pattern-language-co-development.md).
