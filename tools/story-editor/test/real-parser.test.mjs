// Every construct of the syntax table through the editor's tagging and the real parser. Builds `narrative-tool`, and
// is skipped where Swift is not installed.

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import test from "node:test";
import { buildTool } from "../lib/tool.mjs";
import { SceneDocument } from "../public/lines.mjs";
import { checkedMusicEdit } from "../public/music.mjs";
import { REPOSITORY_ROOT } from "../server.mjs";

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
