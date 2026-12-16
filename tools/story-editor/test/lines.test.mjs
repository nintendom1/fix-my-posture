import assert from "node:assert/strict";
import test from "node:test";
import { nodeLines, parseFile, SceneDocument, usualPrefix, visibleText } from "../public/lines.mjs";
import { scene } from "./temporary-root.mjs";

const open = (source = scene) => new SceneDocument(source, { sceneID: "daily" });
const lines = (document) => document.text.split("\n");
const idOf = (document, text) => {
  const line = document.compose().split("\n").find((item) => item.includes(text));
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

test("node lines are everything but blanks, comments, headers, else, labels and random texts", () => {
  const source = [
    'scene a (intro) "A"', "order 2", "note: x", "when rough", "", "// hi", "order matters here",
    "when she looks up", "== top", "random Her (smile):", '  "one"', "", '  "two"', "if rough:", "  -> top",
    "else:", "  Me: ok", "\\random Her:", "Narration",
  ];
  assert.deepEqual(nodeLines(source).map((is, i) => (is ? source[i].trim() : null)).filter(Boolean), [
    "order matters here", "when she looks up", "random Her (smile):", "if rough:", "-> top", "Me: ok",
    "\\random Her:", "Narration",
  ]);
});

test("a hash in the text is not a tag", () => {
  assert.deepEqual(parseFile("We are #1")[0], { text: "We are #1", id: null });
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
  const document = new SceneDocument("Me: Hey!  #wf-004\n[music silence]  #wf-005", { sceneID: "wipe-first" });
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
  const ids = document.compose().split("\n").filter((line) => line.startsWith("Me: Thanks."))
    .map((line) => line.split("#")[1]);
  assert.equal(ids[0], "dy-008");
  assert.match(ids[1], /^dy-[0-9a-z]{5}$/);
});

test("a new id is stable across saves and never collides", () => {
  const values = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 0.5, 0.5];
  const document = new SceneDocument("One.\n", { sceneID: "wipe-first", random: () => values.shift() ?? 0.9 });
  const first = document.compose();
  assert.equal(first, "One.  #wf-00000\n");
  assert.equal(document.compose(), first);
  document.update("One.\nTwo.\n");
  assert.equal(document.compose(), "One.  #wf-00000\nTwo.  #wf-iiiii\n");
});

test("a pasted tag is kept once", () => {
  const document = new SceneDocument("A.  #x-1\n", { sceneID: "x" });
  document.update("A.\nB.  #x-1\n");
  const tags = [...document.compose().matchAll(/#(\S+)/g)].map((match) => match[1]);
  assert.equal(new Set(tags).size, 2);
});

test("the prefix is the scene's most common one, or made from its name", () => {
  assert.equal(usualPrefix(["wf-001", "wf-002", "x-1", "auto-3"], "wipe-first"), "wf");
  assert.equal(usualPrefix([], "wipe-again"), "wa");
  assert.equal(usualPrefix([], "daily"), "da");
});

test("visible text round-trips", () => {
  assert.equal(visibleText(parseFile("a  #a-1\n\n")), "a\n\n");
});
