#!/usr/bin/env node
// Checks queries/lingrep/highlights.scm against the fixtures in test/highlight:
// every alphabetic literal in src/grammar.json is captured under a face other
// than the plain-text ones below, and no span is captured twice. Engines
// resolve a doubly captured span differently: the lingrep-web editor keeps the
// earlier pattern's capture, while the tree-sitter CLI highlighter keeps the
// later one and drops the earlier match's remaining captures.
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const plainFaces = new Set(['comment', 'string', 'variable']);

const keywords = new Set();
(function walk(node) {
  if (Array.isArray(node)) return node.forEach(walk);
  if (node && typeof node === 'object') {
    if (node.type === 'STRING' && /^[A-Za-z_]+$/.test(node.value)) keywords.add(node.value);
    Object.values(node).forEach(walk);
  }
})(JSON.parse(readFileSync('src/grammar.json', 'utf8')).rules);

const { Parser, Language, Query } = await import(pathToFileURL(process.argv[2]));
await Parser.init();
const language = await Language.load('tree-sitter-lingrep.wasm');
const parser = new Parser();
parser.setLanguage(language);
const query = new Query(language, readFileSync('queries/lingrep/highlights.scm', 'utf8'));

// The native test runner checks the same cases against the generated C parser.
const compact = tree => tree.trim().replace(/\s+/g, ' ');
let count = 0;
for (const file of readdirSync('test/corpus')) {
  const text = readFileSync(join('test/corpus', file), 'utf8');
  const sections = text.split(/^={3,}[ \t]*$/m);
  for (let i = 1; i < sections.length; i += 2) {
    const title = sections[i];
    const body = sections[i + 1];
    const [source, expected] = body.split(/^-{3,}\s*$/m);
    const tree = parser.parse(source);
    const label = file + ' ' + title.trim();
    assert.equal(tree.rootNode.hasError, title.includes(':error'), label);
    if (!tree.rootNode.hasError) assert.equal(compact(tree.rootNode.toString()), compact(expected), label);
    tree.delete();
    count++;
  }
}
console.log(count + ' WASM corpus cases passed');

const captured = new Set();
for (const file of readdirSync('test/highlight')) {
  const tree = parser.parse(readFileSync(join('test/highlight', file), 'utf8'));
  const spans = new Set();
  for (const { name, node } of query.captures(tree.rootNode)) {
    const span = node.startIndex + '-' + node.endIndex;
    assert(!spans.has(span), file + ' duplicate capture at ' + span + ' ' + node.text);
    spans.add(span);
    if (!plainFaces.has(name)) {
      for (const word of node.text.split(/[^A-Za-z_]+/)) captured.add(word);
    }
  }
  tree.delete();
}
assert.deepEqual([...keywords].filter(word => !captured.has(word)).sort(), []);
console.log(keywords.size + ' keywords captured without duplicate spans');
