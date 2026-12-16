import assert from "node:assert/strict";
import { promises as fs } from "node:fs";
import test from "node:test";
import { moodsIn, validMoodName, withStoryMood } from "../lib/music-map.mjs";
import { checkedMusicEdit, musicEdit, suggestMoodName } from "../public/music.mjs";

const real = await fs.readFile(new URL(
  "../../../PostureAnalysisApp/Resources/Music/music-map.json", import.meta.url), "utf8");

test("rewriting a mood keeps every other byte of the shipped map", () => {
  const { storyMoods } = JSON.parse(real);
  assert.equal(withStoryMood(real, "meeting", storyMoods.meeting), real);
  assert.equal(withStoryMood(real, "warmth", "x.mp3"),
    real.replace(`"warmth": "${storyMoods.warmth}"`, '"warmth": "x.mp3"'));
  assert.equal(withStoryMood(real, "zeal", "x.mp3"),
    real.replace(`"warmth": "${storyMoods.warmth}"`, `"warmth": "${storyMoods.warmth}",\n    "zeal": "x.mp3"`));
});

test("only the top-level storyMoods is rewritten, braces in names and all", () => {
  const text = '{"a":{"storyMoods":{}},"b":"storyMoods","storyMoods": {"silence": null, "m": "}{.mp3"},\n"z":1}';
  const next = withStoryMood(text, "m", "n.mp3");
  assert.ok(next.startsWith('{"a":{"storyMoods":{}},"b":"storyMoods","storyMoods": {'));
  assert.ok(next.endsWith('},\n"z":1}'));
  assert.deepEqual(JSON.parse(next).storyMoods, { m: "n.mp3", silence: null });
  assert.throws(() => withStoryMood('{"tracks":{}}', "m", "n.mp3"));
});

test("mood names and the moods a scene uses", () => {
  assert.ok(validMoodName("castle-grounds.2_a"));
  for (const name of ["", "A", "a b", "a]", "silence", "keep"]) assert.ok(!validMoodName(name), name);
  const scene = "[music meeting]  #a-1\n  [music unease]\n// [music warmth]\n[music keep]\nSay [music arrival]\n";
  assert.deepEqual([...moodsIn(scene)], ["meeting", "unease"]);
  assert.equal(suggestMoodName("low-fi", {}), "low-fi");
  assert.equal(suggestMoodName("low-fi", { "low-fi": null }), "low-fi-2");
});

/** Applies the edit with the cursor in the line marked `|`. */
function use(marked, mood = "unease") {
  const cursor = marked.indexOf("|");
  const source = marked.replace("|", "");
  const edit = musicEdit(source, cursor, mood);
  const result = source.slice(0, edit.start) + edit.text + source.slice(edit.end);
  assert.equal(result.slice(0, edit.caret).endsWith(`[music ${mood}]`), true, result);
  return result;
}

test("a music line at the cursor is replaced", () => {
  assert.equal(use("A.\n  [music mee|ting]\nB."), "A.\n  [music unease]\nB.");
  assert.equal(use("[music keep]|  #x-1", "silence"), "[music silence]  #x-1");
});

test("otherwise the direction goes above the line, at its indentation", () => {
  assert.equal(use("if rough:\n  Sl|ow.\nDone."), "if rough:\n  [music unease]\n  Slow.\nDone.");
  assert.equal(use("A.\n|\nB."), "A.\n[music unease]\n\nB.");
  assert.equal(use("A.\n|"), "A.\n[music unease]\n");
});

test("it never lands above the header, inside random, or between a block and its else", () => {
  const header = 'scene x (repeatable) "X"\norder 2\n\n';
  assert.equal(use(`|${header}A.`), `${header}[music unease]\nA.`);
  assert.equal(use(`|${header}[music arrival]\nA.`), `${header}[music unease]\nA.`);
  assert.equal(use('random Her:\n  "one"\n  "tw|o"'), '[music unease]\nrandom Her:\n  "one"\n  "two"');
  assert.equal(use("if rough:\n  A.\nel|se:\n  B."), "if rough:\n  A.\n  [music unease]\nelse:\n  B.");
});

test("it never lands among random texts, from a blank line or an else", () => {
  assert.equal(use("random:\n  a\n|\n  b"), "[music unease]\nrandom:\n  a\n\n  b");
  assert.equal(use("if rough:\n  random:\n    a\n    b\nel|se:\n  C."),
    "if rough:\n  random:\n    a\n    b\n  [music unease]\nelse:\n  C.");
});

test("before elif after a nested if, it joins the outer block", () => {
  assert.equal(use("if a:\n  if b:\n    Hi.\nel|if c:\n  C."),
    "if a:\n  if b:\n    Hi.\n  [music unease]\nelif c:\n  C.");
});

test("an edit the parser does not read as a node line is refused", async () => {
  await assert.rejects(checkedMusicEdit("A.", 0, "unease", async () => [2]), /was not added/);
  await assert.rejects(checkedMusicEdit("A.", 0, "unease", async () => undefined), /was not added/);
  assert.equal((await checkedMusicEdit("A.", 0, "unease", async () => [1, 2])).text, "[music unease]\n");
});
