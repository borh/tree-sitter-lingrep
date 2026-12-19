//! tree-sitter-lingrep grammar for Rust
//!
//! This crate provides the tree-sitter grammar for the lingrep patterns.

use tree_sitter_language::LanguageFn;

extern "C" {
    fn tree_sitter_lingrep() -> *const ();
}

/// The tree-sitter [`LanguageFn`][LanguageFn] for this grammar.
///
/// [LanguageFn]: https://docs.rs/tree-sitter-language/*/tree_sitter_language/struct.LanguageFn.html
pub const LANGUAGE: LanguageFn = unsafe { LanguageFn::from_raw(tree_sitter_lingrep) };

/// The content of the [`node-types.json`][] file for this grammar.
///
/// [`node-types.json`]: https://tree-sitter.github.io/tree-sitter/using-parsers#static-node-types
pub const NODE_TYPES: &str = include_str!("../../src/node-types.json");

/// The content of the `grammar.json` file for this grammar.
pub const GRAMMAR_JSON: &str = include_str!("../../src/grammar.json");

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rust_parser_loads_the_generated_grammar() {
        let mut parser = tree_sitter::Parser::new();
        parser.set_language(&LANGUAGE.into()).unwrap();
        let tree = parser
            .parse("pair := a:[] b:[] where next_word($a, $b).", None)
            .unwrap();
        assert!(!tree.root_node().has_error());
    }

    #[test]
    fn incomplete_search_recovers_at_the_end_of_the_operand() {
        let mut parser = tree_sitter::Parser::new();
        parser.set_language(&LANGUAGE.into()).unwrap();
        for (line_break, invalid) in [("\r", false), ("\n", true), ("\r\n", true)] {
            let source = format!("p := [lemma ~ /a{line_break}b/].");
            let tree = parser.parse(&source, None).unwrap();
            assert_eq!(tree.root_node().has_error(), invalid, "{source:?}");
        }
        let source = "p := [lemma ~ /broken].\nq := [lemma ~ /fine/].\nr := [].";
        let tree = parser.parse(source, None).unwrap();
        let root = tree.root_node();
        let broken = root.named_child(0).unwrap();
        assert!(broken.has_error());
        let end = source.find(']').unwrap();
        let regex = broken.descendant_for_byte_range(end - 1, end).unwrap();
        let missing = regex.child(regex.child_count() as u32 - 1).unwrap();
        assert_eq!(missing.byte_range(), end..end);
        assert!(missing.is_missing(), "{missing:?}");
        assert_eq!(missing.kind(), "/");
        for (index, name) in [(1, "q"), (2, "r")] {
            let definition = root.named_child(index).unwrap();
            assert!(!definition.has_error());
            assert_eq!(
                &source[definition.child_by_field_name("name").unwrap().byte_range()],
                name
            );
        }
    }
}
