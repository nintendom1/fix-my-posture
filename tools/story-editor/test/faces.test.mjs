import assert from "node:assert/strict";
import test from "node:test";
import { checkedFaceEdit, faceEdit } from "../public/faces.mjs";
import { SceneDocument } from "../public/lines.mjs";

/** Applies the edit with the cursor in the line marked `|`. */
function use(marked, name = "smug") {
  const cursor = marked.indexOf("|");
  const source = marked.replace("|", "");
  const edit = faceEdit(source, cursor, name);
  return edit && source.slice(0, edit.start) + edit.text + source.slice(edit.end);
}

test("a spoken line gets, changes and loses its face", () => {
  assert.equal(use('Her: "Oo|f"'), 'Her (smug): "Oof"');
  assert.equal(use('  Her (sad): "So|rry."  #fr-001'), '  Her (smug): "Sorry."  #fr-001');
  assert.equal(use("Me: Wait| huh?"), "Me (smug): Wait huh?");
  assert.equal(use('Her (sad): "So|rry."', null), 'Her: "Sorry."');
});

test("narration gets, changes and loses its face", () => {
  assert.equal(use("A.\n  She turns| her head.\nB."), "A.\n  (smug) She turns her head.\nB.");
  assert.equal(use("(shocked) She| turns."), "(smug) She turns.");
  assert.equal(use("(shocked) She| turns.", null), "She turns.");
  assert.equal(use("She| turns.", null), "She turns.");
});

test("a random line, and a text inside it, put the face on the random line", () => {
  const block = 'random Her:\n  "Hello."\n  "Welcome back."';
  const faced = 'random Her (smug):\n  "Hello."\n  "Welcome back."';
  assert.equal(use(`|${block}`), faced);
  assert.equal(use(block.replace("back", "ba|ck")), faced);
  assert.equal(use("random (sad):|\n  One."), "random (smug):\n  One.");
});

test("lines that are not spoken or narration are left alone", () => {
  for (const line of ['scene daily (repeatable) "Daily"', "order 2", "note: draft", "// com|ment", "[music meeting]",
    "if rough:", "else:", "== top", "-> top", "\\Her: not a speaker", ""]) {
    assert.equal(use(`${line.replace("|", "")}|`), null, line);
  }
});

test("an edit the parser would not read as a line is refused", async () => {
  await assert.rejects(checkedFaceEdit("A.", 0, "smug", () => Promise.resolve([])), /spoken or narration line/);
  const edit = await checkedFaceEdit("A.", 0, "smug", () => Promise.resolve([1]));
  assert.equal(edit.text, "(smug) ");
});

test("a short line keeps its id when it gets a face", () => {
  for (const [before, after] of [['Her: "Oof"', 'Her (delighted): "Oof"'], ["Oh.", "(delighted) Oh."]]) {
    const scene = new SceneDocument(`A line.  #x-1\n${before}  #x-2\nAnother.  #x-3`, { nodeLines: [1, 2, 3] });
    scene.update(`A line.\n${after}\nAnother.`);
    assert.deepEqual(scene.entries.map((entry) => entry.id), ["x-1", "x-2", "x-3"]);
  }
});
