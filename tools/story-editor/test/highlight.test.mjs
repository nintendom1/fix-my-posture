import assert from "node:assert/strict";
import test from "node:test";
import { highlight, tokens, underline } from "../public/highlight.mjs";

const classes = (line, options) => tokens(line, options).filter((piece) => piece.text.trim())
  .map((piece) => piece.cls);

test("pieces join back to the line", () => {
  for (const line of ["", "  Her (sad): \"Hi {story_workouts}\"", "if rough:", "(shocked) Oh.", "random Me:",
    "scene a (intro) \"A\"", "[gym shown; her x 1]", "// c", "-> a b", "== x", "\\Her: no"]) {
    assert.equal(tokens(line, { inHeader: true }).map((piece) => piece.text).join(""), line);
  }
});

test("constructs get their colours", () => {
  assert.deepEqual(classes("Her (sad): \"Hi\""), ["speaker", "expression", "speaker", "speech"]);
  assert.deepEqual(classes("if rough:"), ["keyword", "condition", "keyword"]);
  assert.deepEqual(classes("[end]"), ["direction"]);
  assert.deepEqual(classes("Did {workout_milestone}!"), ["narration", "fill", "narration"]);
  assert.deepEqual(classes("order 2", { inHeader: true }), ["keyword", "header"]);
  assert.deepEqual(classes("order 2"), ["narration"]);
});

test("a problem underlines from its column and escapes the text", () => {
  const marked = underline(tokens("Her: <b>"), 6, "error");
  assert.deepEqual(marked.filter((piece) => piece.mark).map((piece) => piece.text).join(""), "<b>");
  const html = highlight("Her: <b>\n", [{ line: 1, column: 99, severity: "warning" }]);
  assert.match(html, /problem-warning/);
  assert.match(html, /mark-warning/);
  assert.doesNotMatch(html, /<b>/);
  assert.equal(html.match(/class="line/g).length, 2);
});
