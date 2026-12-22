// Every construct of the syntax table through the editor's tagging and the real parser. Builds `narrative-tool`, and
// is skipped where Swift is not installed.

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { promises as fs } from "node:fs";
import path from "node:path";
import test from "node:test";
import { buildTool } from "../lib/tool.mjs";
import { checkedFaceEdit } from "../public/faces.mjs";
import { SceneDocument } from "../public/lines.mjs";
import { checkedMusicEdit } from "../public/music.mjs";
import { createServer, REPOSITORY_ROOT } from "../server.mjs";
import { temporaryRoot } from "./temporary-root.mjs";

const TAG_LIKE = /#[a-z0-9._-]*-[a-z0-9._-]*/;
const HEADER = 'scene x (repeatable) "X"';

/** Every string the scene would show or remember, ids aside. */
function texts(value, key = "") {
  if (typeof value === "string") return key === "id" ? [] : [value];
  if (!value || typeof value !== "object") return [];
  return Object.entries(value).flatMap(([name, item]) => texts(item, name));
}

const skip = spawnSync("swift", ["--version"]).status === 0 ? false : "Swift is not installed";

test("no syntax example ends up with an id in its text", { skip, timeout: 900_000 }, async () => {
  const tool = await buildTool(REPOSITORY_ROOT);
  const { constructs } = await tool("syntax");
  const examples = [
    ...constructs.map((construct) => [construct.id, construct.group, construct.example]),
    ["random-bare", "Lines", 'random:\n  "one"\n  "two"'],
    ["random-face", "Lines", 'random (smile):\n  "one"'],
    ["repeated-header", "Header", "note: one\nnote: two"],
    ["indented-header", "Header", "  order 2"],
    ["tab-indent", "Lines", 'if rough:\n\trandom Me:\n\t\t"one"'],
  ];
  for (const [name, group, example] of examples) {
    const source = group !== "Header" ? `${HEADER}\n\n${example}\n`
      : example.startsWith("scene ") ? `${example}\n\nA.\n` : `${HEADER}\n${example}\n\nA.\n`;
    const { nodeLines } = await tool("parse", [], source);
    const saved = new SceneDocument(source, { sceneID: "x", nodeLines }).compose(nodeLines);
    const { scene, problems } = await tool("parse", [], saved);
    assert.ok(scene, `${name}: ${JSON.stringify(problems)}`);
    for (const text of texts(scene)) assert.doesNotMatch(text, TAG_LIKE, `${name}: ${saved}`);
    assert.deepEqual(problems.filter((problem) => problem.message.includes("has no id")), [], name);
    const reopened = new SceneDocument(saved, { sceneID: "x", nodeLines });
    assert.doesNotMatch(reopened.text, TAG_LIKE, name);
  }
});

test("Use here is a node line to the parser, or is refused", { skip, timeout: 900_000 }, async () => {
  const tool = await buildTool(REPOSITORY_ROOT);
  const nodeLinesOf = async (text) => (await tool("parse", [], text)).nodeLines;
  for (const marked of [
    "random:\n  a\n|\n  b",
    "if rough:\n  random:\n    a\n    b\nel|se:\n  C.",
    "if rough:\n  if rough:\n    Hi.\nel|if streak_milestone > 0:\n  C.",
  ]) {
    const source = `${HEADER}\n\n${marked}\n`;
    const edit = await checkedMusicEdit(source.replace("|", ""), source.indexOf("|"), "unease", nodeLinesOf);
    const result = source.replace("|", "").slice(0, edit.start) + edit.text + source.replace("|", "").slice(edit.end);
    const { scene, problems } = await tool("parse", [], result);
    assert.ok(scene, JSON.stringify(problems));
    for (const text of texts(scene)) assert.doesNotMatch(text, /\[music/, result);
  }
  // A direction already among the texts is not rewritten as if it were one.
  const bad = `${HEADER}\n\nrandom:\n  a\n  [music keep]\n`;
  await assert.rejects(checkedMusicEdit(bad, bad.indexOf("[music"), "unease", nodeLinesOf), /was not added/);
});

test("a face changes only that, whatever the line says without it", { skip, timeout: 900_000 }, async () => {
  const tool = await buildTool(REPOSITORY_ROOT);
  const sceneOf = async (text) => (await tool("parse", [], text)).scene;
  const set = async (marked, name) => {
    const whole = `${HEADER}\n\n${marked}\n[end]\n`;
    const source = whole.replace("|", "");
    const edit = await checkedFaceEdit(source, whole.indexOf("|"), name, sceneOf);
    return (source.slice(0, edit.start) + edit.text + source.slice(edit.end)).slice(HEADER.length + 2, -"\n[end]\n".length);
  };
  for (const [marked, name, expected] of [
    ["She |turns.", "sad", "(sad) She turns."],
    ["(sad) She |turns.", null, "She turns."],
    ["(sad) [e|nd]", null, "\\[end]"],
    ["\\[e|nd]", "sad", "(sad) [end]"],
    ["(sad) Her: He|llo.", null, "\\Her: Hello."],
    ["(sad) -> t|op", null, "\\-> top"],
    ['Her: "Hel|lo."', "sad", 'Her (sad): "Hello."'],
    ["random Her   (sad):\n  O|ne.\n  Two.", "smile", "random Her (smile):\n  One.\n  Two."],
    ["random  Her (sad) :|\n  One.", null, "random  Her:\n  One."],
    ["random Her   (sad) :\n  O|ne.", "sad", "random Her   (sad) :\n  One."],
    ["random Her:\n  One.\n// note\n  T|wo.", "sad", "random Her (sad):\n  One.\n// note\n  Two."],
    ["(sad) \tHel|lo.", null, "Hello."],
    // A tab is two columns, so the last line is outside the block.
    ["if rough:\n\trandom Her:\n\t\tOne.\n  O|h.", "sad", "if rough:\n\trandom Her:\n\t\tOne.\n  (sad) Oh."],
    ["if rough:\n  O|h.\nelse:\n  Hi.", "sad", "if rough:\n  (sad) Oh.\nelse:\n  Hi."],
  ]) assert.equal(await set(marked, name), expected, marked);
  // The app refuses the whole story when the player's line has a face.
  for (const marked of ["Me: Wa|it.", "random Me:\n  Wa|it."]) await assert.rejects(set(marked, "smile"), /player has no face/);
  assert.equal(await set("Me (smile): Wa|it.", null), "Me: Wait.");
});

test("a new scene's order is free as the parser reads the others", { skip, timeout: 900_000 }, async (t) => {
  const { root, resources } = await temporaryRoot();
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  const scenes = path.join(resources, "Story/scenes");
  await fs.writeFile(path.join(scenes, "one.scene"), '  scene one ( repeatable ) "One"\n  order 1\n\nA.\n');
  const server = createServer({ root, tool: await buildTool(REPOSITORY_ROOT) });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const response = await fetch(`http://127.0.0.1:${server.address().port}/api/scenes`, { method: "POST",
    headers: { "x-story-editor": "1" }, body: JSON.stringify({ id: "two", kind: "repeatable", title: "Two" }) });
  assert.equal(response.status, 201, await response.text());
  assert.match(await fs.readFile(path.join(scenes, "two.scene"), "utf8"), /^order 2$/m);
});
