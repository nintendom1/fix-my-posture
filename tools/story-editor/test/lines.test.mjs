import assert from "node:assert/strict";
import test from "node:test";
import { cutEdit, lineAt, parseFile, pasteEdit, SceneDocument, usualPrefix, visibleText } from "../public/lines.mjs";
import { fakeNodeLines } from "./fake-node-lines.mjs";
import { scene } from "./temporary-root.mjs";

const load = (source, options = {}) => new SceneDocument(source, { nodeLines: fakeNodeLines(source), ...options });
const compose = (document) => document.compose(fakeNodeLines(document.text));
const open = (source = scene) => load(source, { sceneID: "daily" });
const lines = (document) => document.text.split("\n");
const idOf = (document, text) => {
  const line = compose(document).split("\n").find((item) => item.includes(text));
  return /#(\S+)$/.exec(line ?? "")?.[1];
};
const edit = (document, change) => {
  const next = lines(document);
  change(next);
  document.update(next.join("\n"));
};

test("the textarea shows no tags and saving an untouched file changes nothing", () => {
  const document = open();
  assert.doesNotMatch(document.text, /#dy-/);
  assert.equal(document.compose(), scene.replace(/\r\n/g, "\n"));
});

test("only the parser's node lines are tagged", () => {
  const document = new SceneDocument('random:\n  "one"\n', { sceneID: "x", nodeLines: [] });
  assert.match(document.compose([1]), /^random: {2}#x-[0-9a-z]{5}\n {2}"one"\n$/);
});

test("without the parser only lines that have an id are tagged", () => {
  const document = open();
  edit(document, (next) => next.splice(3, 0, "A new line."));
  const composed = document.compose(null).split("\n");
  assert.equal(composed[3], "A new line.");
  assert.ok(composed.includes("Me: Thanks.  #dy-008"));
});

test("a tag follows two spaces or a tab, as the parser reads it", () => {
  assert.deepEqual(parseFile("We are #1", [1])[0], { text: "We are #1", id: null });
  assert.deepEqual(parseFile("A.\t#x-1", [1])[0], { text: "A.", id: "x-1" });
});

test("identical lines keep their own ids when one moves", () => {
  const source = "[end]  #x-1\nA.  #x-2\nB.  #x-3\nC.  #x-4\n[end]  #x-5";
  const document = new SceneDocument(source, { sceneID: "x", nodeLines: [1, 2, 3, 4, 5] });
  document.update("A.\nB.\nC.");
  document.update("A.\nB.\nC.\n[end]");
  assert.match(document.compose(fakeNodeLines(document.text)), /\[end\] {2}#x-5$/);
});

test("an id stays with a line edited in place", () => {
  const document = open();
  edit(document, (next) => { next[next.indexOf("Me: Thanks.")] = "Me: Thank you so much."; });
  assert.equal(idOf(document, "Thank you so much"), "dy-008");
});

test("typing a line over from nothing keeps its id", () => {
  const document = open();
  const at = lines(document).indexOf("Me: Thanks.");
  for (const value of ["", "O", "Ok then"]) edit(document, (next) => { next[at] = value; });
  assert.equal(idOf(document, "Ok then"), "dy-008");
});

test("inserting and deleting lines above moves ids with their lines", () => {
  const document = open();
  edit(document, (next) => next.splice(3, 0, "A new line.", "Another."));
  edit(document, (next) => next.splice(next.indexOf("[music meeting]"), 1));
  assert.equal(idOf(document, "Me: Thanks."), "dy-008");
  assert.equal(idOf(document, "[end]"), "dy-009");
  assert.match(idOf(document, "A new line."), /^dy-[0-9a-z]{5}$/);
});

test("editing and inserting in one change pairs the edited line, not the new one", () => {
  const document = open();
  edit(document, (next) => {
    const at = next.indexOf("Me: Thanks.");
    next.splice(at, 1, "Something unrelated entirely.", "Me: Thanks a lot.");
  });
  assert.equal(idOf(document, "Thanks a lot"), "dy-008");
});

test("a line extended and followed by a similar new line keeps its id", () => {
  const document = load("Me: Hey!  #wf-004\n[music silence]  #wf-005", { sceneID: "wipe-first" });
  document.update("Me: Hey! Anyone here?\nMe: Hello?\n[music silence]");
  assert.equal(idOf(document, "Anyone here?"), "wf-004");
  assert.notEqual(idOf(document, "Me: Hello?"), "wf-004");
});

test("pasting over a block keeps the ids of the lines that stayed", () => {
  const document = open();
  edit(document, (next) => {
    const at = next.indexOf("if rough:");
    next.splice(at, 4, "if rough:", '  Her (sad): "Take it very easy next time."', "else:",
      '  Her (delighted): "Nice work!"');
  });
  assert.equal(idOf(document, "if rough:"), "dy-005");
  assert.equal(idOf(document, "very easy"), "dy-006");
  assert.equal(idOf(document, "Nice work"), "dy-007");
});

test("cut and paste, and undo of a delete, give a line its id back", () => {
  const document = open();
  edit(document, (next) => next.splice(next.indexOf("Me: Thanks."), 1));
  edit(document, (next) => next.splice(3, 0, "Me: Thanks."));
  assert.equal(idOf(document, "Me: Thanks."), "dy-008");
  const before = document.text;
  document.update("");
  document.update(before);
  assert.equal(idOf(document, "[end]"), "dy-009");
});

test("a copied line gets its own id and the original keeps its id", () => {
  const document = open();
  edit(document, (next) => next.splice(next.indexOf("Me: Thanks.") + 1, 0, "Me: Thanks."));
  const ids = compose(document).split("\n").filter((line) => line.startsWith("Me: Thanks."))
    .map((line) => line.split("#")[1]);
  assert.equal(ids[0], "dy-008");
  assert.match(ids[1], /^dy-[0-9a-z]{5}$/);
});

test("a new id is stable across saves and never collides", () => {
  const values = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 0.5, 0.5];
  const document = load("One.\n", { sceneID: "wipe-first", random: () => values.shift() ?? 0.9 });
  const first = compose(document);
  assert.equal(first, "One.  #wf-00000\n");
  assert.equal(compose(document), first);
  document.update("One.\nTwo.\n");
  assert.equal(compose(document), "One.  #wf-00000\nTwo.  #wf-iiiii\n");
});

test("a pasted tag is kept once", () => {
  const document = load("A.  #x-1\n", { sceneID: "x" });
  document.update("A.\nB.  #x-1\n");
  const tags = [...compose(document).matchAll(/#(\S+)/g)].map((match) => match[1]);
  assert.equal(new Set(tags).size, 2);
});

test("the prefix is the scene's most common one, or made from its name", () => {
  assert.equal(usualPrefix(["wf-001", "wf-002", "x-1", "auto-3"], "wipe-first"), "wf");
  assert.equal(usualPrefix([], "wipe-again"), "wa");
  assert.equal(usualPrefix([], "daily"), "da");
});

test("visible text round-trips", () => {
  assert.equal(visibleText(parseFile("a  #a-1\n\n", [1])), "a\n\n");
});

test("without nodeLines the tags are hidden, and a reload keeps the replaced text's ids", () => {
  const blind = new SceneDocument("// see  #a-note\nA.  #x-aaaaa", { nodeLines: null });
  assert.equal(blind.text, "// see  #a-note\nA.");
  assert.equal(blind.compose(null), "// see  #a-note\nA.  #x-aaaaa");

  const typed = new SceneDocument("A.  #x-aaaaa\nMine.  #x-bbbbb", { nodeLines: [1, 2] });
  const reloaded = new SceneDocument("A.  #x-aaaaa", { nodeLines: [1] });
  reloaded.inherit(typed);
  reloaded.update("A.\nMine.");
  assert.equal(reloaded.compose([1, 2]), "A.  #x-aaaaa\nMine.  #x-bbbbb");
});

// MARK: Whole lines

const applied = (value, { start, end, text = "" }) => value.slice(0, start) + text + value.slice(end);

test("cutting a line keeps the column on the line that moves up", () => {
  const cut = (value, at) => {
    const edit = cutEdit(value, at);
    return [applied(value, edit), edit.caret];
  };
  assert.deepEqual(cut("abc\ndefg\nhi", 2), ["defg\nhi", 2]); // first
  assert.deepEqual(cut("abc\ndefg\nhi", 7), ["abc\nhi", 6]); // middle, column clamped
  assert.deepEqual(cut("abc\ndefg\nhi", 10), ["abc\ndefg", 5]); // last
  assert.deepEqual(cut("abc", 2), ["", 0]); // only
  assert.deepEqual(cut("", 0), ["", 0]);
  assert.deepEqual(cut("\nb", 0), ["b", 0]); // a leading empty line
});

test("a pasted line goes above the cursor's line and the cursor stays with its text", () => {
  for (const at of [4, 6, 8]) {
    const edit = pasteEdit("abc\ndefg", at, "new\n");
    assert.equal(applied("abc\ndefg", edit), "abc\nnew\ndefg");
    assert.equal(edit.caret, at + 4);
  }
  assert.equal(lineAt("\nb", 0).index, 0);
});

/** Cuts or pastes as the editor does: the document first, then the textarea's new value. */
const cutAt = (document, index) => {
  const line = document.cutLine(index);
  document.update(document.text);
  return line;
};
const pasteAt = (document, index, line) => {
  document.pasteLine(index, line);
  document.update(document.text);
};
const tagged = (source) => new SceneDocument(source, { sceneID: "x", nodeLines: source.split("\n").map((_, i) => i + 1) });
const ids = (document) => document.entries.map((entry) => entry.id);

test("a cut line pasted elsewhere keeps its id, once", () => {
  const document = tagged("A.  #x-1\nB.  #x-2\nC.  #x-3");
  const line = cutAt(document, 0);
  pasteAt(document, 2, line);
  assert.equal(document.compose([1, 2, 3]), "B.  #x-2\nC.  #x-3\nA.  #x-1");
  pasteAt(document, 0, line);
  const composed = document.compose([1, 2, 3, 4]).split("\n");
  assert.equal(composed[3], "A.  #x-1");
  assert.match(composed[0], /^A\. {2}#x-[0-9a-z]{5}$/);
});

test("a copied line pasted as a duplicate gets a new id and the original keeps its own", () => {
  const document = tagged("A.  #x-1\nB.  #x-2");
  pasteAt(document, 0, document.copyLine(0));
  const composed = document.compose([1, 2, 3]).split("\n");
  assert.match(composed[0], /^A\. {2}#x-[0-9a-z]{5}$/);
  assert.equal(composed[1], "A.  #x-1");
});

test("the right one of two identical lines is cut, and undo and redo restore each id", () => {
  const document = tagged("[end]  #x-1\n[end]  #x-2\nA.  #x-3");
  const line = cutAt(document, 0);
  assert.equal(line.id, "x-1");
  assert.deepEqual(ids(document), ["x-2", "x-3"]);
  document.update("[end]\n[end]\nA.");
  assert.deepEqual(ids(document), ["x-1", "x-2", "x-3"]);
  document.update("[end]\nA.");
  assert.deepEqual(ids(document), ["x-2", "x-3"]);
  pasteAt(document, 2, line);
  assert.deepEqual(ids(document), ["x-2", "x-3", "x-1"]);
  document.update("[end]\nA.");
  assert.deepEqual(ids(document), ["x-2", "x-3"]);
});

test("the only line can be cut and pasted back, and another scene's cut line gets a new id", () => {
  const document = tagged("A.  #x-1");
  const line = cutAt(document, 0);
  assert.equal(document.text, "");
  pasteAt(document, 0, line);
  assert.deepEqual([document.text, ids(document)], ["A.\n", ["x-1", null]]);
  const other = new SceneDocument("B.  #y-1", { sceneID: "y", nodeLines: [1] });
  pasteAt(other, 0, line);
  assert.deepEqual(ids(other), [null, "y-1"]);
});
