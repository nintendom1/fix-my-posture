import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { promises as fs } from "node:fs";
import { request as httpRequest } from "node:http";
import path from "node:path";
import test from "node:test";
import { createServer, PLAYED_SCENES } from "../server.mjs";
import { fakeTool } from "./fake-tool.mjs";
import { scene, temporaryRoot } from "./temporary-root.mjs";

const hash = (text) => createHash("sha256").update(text).digest("hex");

async function start(t, overrides) {
  const { root, resources } = await temporaryRoot();
  const tool = fakeTool(overrides);
  const server = createServer({ root, tool });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address();
  t.after(async () => {
    server.close();
    await fs.rm(root, { recursive: true, force: true });
  });
  // `http.request` sends the path as written; `fetch` would resolve `..` before the server saw it.
  const call = (url, { method = "GET", body, headers = {} } = {}) => new Promise((resolve, reject) => {
    const writes = method !== "GET" ? { "x-story-editor": "1" } : {};
    const request = httpRequest({ host: "127.0.0.1", port, path: url, method, headers: { ...writes, ...headers } },
      (response) => {
        const chunks = [];
        response.on("data", (chunk) => chunks.push(chunk));
        response.on("end", () => {
          const text = Buffer.concat(chunks).toString();
          let json;
          try { json = JSON.parse(text); } catch { json = null; }
          resolve({ status: response.statusCode, headers: response.headers, text, json });
        });
      });
    request.on("error", reject);
    request.end(body === undefined ? undefined : typeof body === "string" ? body : JSON.stringify(body));
  });
  const file = (name) => fs.readFile(path.join(resources, name), "utf8");
  return { call, tool, root, resources, file };
}

test("lists scenes with played state and reads one", async (t) => {
  const { call, resources } = await start(t);
  await fs.writeFile(path.join(resources, "Story/scenes/camera-demo.scene"), 'scene camera-demo (intro) "Demo"\n');
  const list = await call("/api/scenes");
  assert.deepEqual(list.json, [
    { id: "daily", title: "Daily visit", kind: "repeatable", played: true },
    { id: "camera-demo", title: "Demo", kind: "repeatable", played: false },
  ]);
  const read = (await call("/api/scenes/daily")).json;
  assert.equal(read.text, scene);
  assert.equal(read.version, hash(scene));
  assert.ok(read.nodeLines.length);
  assert.equal((await call("/api/scenes/missing")).status, 404);
});

test("saves even when the scene has errors or the tool fails", async (t) => {
  const problem = { line: 1, column: 1, severity: "error", message: "bad" };
  let fail = false;
  const { call, file, resources } = await start(t, {
    parse: () => { if (fail) throw new Error("boom"); return { ok: false, scene: null, problems: [problem] }; },
  });
  const saved = await call("/api/scenes/daily", { method: "PUT", body: { text: "oops", version: hash(scene) } });
  assert.equal(saved.json.version, hash("oops\n"));
  assert.deepEqual(saved.json.problems, [problem]);
  assert.equal(await file("Story/scenes/daily.scene"), "oops\n");
  fail = true;
  const unchecked = await call("/api/scenes/daily", { method: "PUT", body: { text: "again\n", version: hash("oops\n") } });
  assert.equal(unchecked.status, 200);
  assert.equal(unchecked.json.problems[0].severity, "warning");
  assert.equal(await file("Story/scenes/daily.scene"), "again\n");
  assert.deepEqual((await fs.readdir(path.join(resources, "Story/scenes"))).sort(), ["daily.scene", "linked.scene"]);
});

test("never overwrites a change or a deletion it was not told about", async (t) => {
  const { call, file, resources } = await start(t);
  const target = path.join(resources, "Story/scenes/daily.scene");
  const put = (version) => call("/api/scenes/daily", { method: "PUT", body: { text: "mine\n", version } });
  await fs.writeFile(target, "theirs\n");
  const changed = await put(hash(scene));
  assert.deepEqual([changed.status, changed.json.version], [409, hash("theirs\n")]);
  assert.equal(await file("Story/scenes/daily.scene"), "theirs\n");
  assert.equal((await put(changed.json.version)).status, 200);
  await fs.unlink(target);
  const deleted = await put(hash("mine\n"));
  assert.deepEqual([deleted.status, deleted.json.version], [409, null]);
  assert.equal((await put(null)).status, 200);
  assert.equal(await file("Story/scenes/daily.scene"), "mine\n");
  assert.equal((await put(null)).status, 409);
  assert.equal((await put(undefined)).status, 400);
});

test("a new scene that cannot be listed leaves no file, so it can be tried again", async (t) => {
  const { call, resources } = await start(t);
  const body = { id: "rainy-day", kind: "repeatable", title: "Rainy day" };
  const folder = path.join(resources, "Story");
  await fs.chmod(folder, 0o555);
  t.after(() => fs.chmod(folder, 0o755).catch(() => {}));
  assert.equal((await call("/api/scenes", { method: "POST", body })).status, 500);
  await fs.chmod(folder, 0o755);
  assert.equal((await call("/api/scenes", { method: "POST", body })).status, 201);
});

test("the played badge lists the scene ids StoryProgress picks", async () => {
  const source = await fs.readFile(new URL(
    "../../../Packages/StoryProgress/Sources/StoryProgress/StoryProgress.swift", import.meta.url), "utf8");
  const block = /enum StorySceneID \{([\s\S]*?)\n\}/.exec(source)[1];
  const ids = [...block.matchAll(/static let \w+ = "([^"]+)"/g)].map((match) => match[1]);
  assert.deepEqual([...PLAYED_SCENES].sort(), ids.sort());
});

test("changes a mood's track, and only on the map it was read from", async (t) => {
  const { call, file, resources } = await start(t);
  const map = '{\n  "storyMoods": {\n    "meeting": "a.mp3",\n    "silence": null\n  },\n' +
    '  "tracks": {"a": {"file": "a.mp3", "gainDb": -3, "loops": true, "seconds": 9}, "b": {"file": "b.mp3"}},\n' +
    '  "unusedSources": ["c d.mp3"]\n}\n';
  await fs.writeFile(path.join(resources, "Music/music-map.json"), map);
  const read = (await call("/api/music")).json;
  assert.deepEqual([read.version, read.usage.meeting], [hash(map), ["daily"]]);
  assert.equal(read.tracks[0].url, "/music/a.mp3");
  assert.equal(read.unused[0].url, "/music/c%20d.mp3");
  const put = (body, headers) => call("/api/music", { method: "PUT", body: { version: hash(map), ...body }, headers });
  for (const bad of [{ mood: "silence", file: "a.mp3" }, { mood: "Bad Name", file: "a.mp3" },
    { mood: "new", file: "c d.mp3" }]) assert.equal((await put(bad)).status, 400, bad.mood);
  assert.equal((await put({ mood: "new", file: "b.mp3" }, { "x-story-editor": "0" })).status, 403);
  assert.equal(await file("Music/music-map.json"), map);
  assert.equal((await put({ mood: "meeting", file: "b.mp3" })).status, 200);
  const changed = map.replace('"meeting": "a.mp3"', '"meeting": "b.mp3"');
  assert.equal(await file("Music/music-map.json"), changed);
  assert.equal((await put({ mood: "new", file: "a.mp3" })).status, 409);
  assert.equal(await file("Music/music-map.json"), changed);
});

test("creates a scene from a template and adds it to the order only", async (t) => {
  const { call, file } = await start(t);
  const body = { id: "rainy-day", kind: "repeatable", title: "Rainy day" };
  assert.equal((await call("/api/scenes", { method: "POST", body })).status, 201);
  const text = await file("Story/scenes/rainy-day.scene");
  assert.match(text, /^scene rainy-day \(repeatable\) "Rainy day"\n/);
  assert.match(text, /\[end\] {2}#rd-[0-9a-z]{5}\n/);
  assert.equal(await file("Story/story.json"),
    '{\n  "order": ["daily", "rainy-day"],\n  "speakerNames": {"me": "Me", "companion": null},\n  "flags": []\n}\n');
  assert.equal((await call("/api/scenes", { method: "POST", body })).status, 409);
  for (const bad of [{ ...body, id: "../x" }, { ...body, id: "ok", kind: "nope" }, { ...body, id: "ok", title: 'a"b' }]) {
    assert.equal((await call("/api/scenes", { method: "POST", body: bad })).status, 400);
  }
});

test("passes parse and play to the tool with the story file and flags", async (t) => {
  const { call, tool } = await start(t);
  await call("/api/parse", { method: "POST", body: { text: "A." } });
  assert.equal(tool.calls[0].flags[0], "--story");
  assert.ok(tool.calls[0].flags[1].endsWith("Story/story.json"));
  const played = await call("/api/play",
    { method: "POST", body: { text: "B.", facts: { workout_rough: 1 }, picks: { "dy-003": 1 }, line: 4 } });
  assert.equal(played.json.boxes.length > 0, true);
  assert.deepEqual(tool.calls[1], { command: "play", input: "B.",
    flags: ["--facts", '{"workout_rough":1}', "--picks", '{"dy-003":1}', "--line", "4"] });
});

test("reports the syntax table and assets", async (t) => {
  const { call } = await start(t);
  const syntax = (await call("/api/syntax")).json;
  assert.ok(syntax.constructs.length);
  assert.deepEqual([syntax.expressions, syntax.moods, syntax.cues], [["normal", "smile"], ["meeting", "silence"],
    ["chime"]]);
  const assets = (await call("/api/assets")).json;
  assert.equal(assets.moods.meeting, "/music/low%20fi%20(test).mp3");
  assert.equal(assets.moods.silence, null);
  assert.equal(assets.moodGains.meeting, -12);
  assert.equal(assets.sprites.full.faces.smile, "/art/Sprites/full/face-smile.png");
  assert.equal(assets.presentation.screen.width, 393);
});

test("serves media, with ranges, and nothing outside its folders", async (t) => {
  const { call } = await start(t);
  assert.equal((await call("/music/low%20fi%20(test).mp3")).text, "0123456789");
  const part = await call("/music/low%20fi%20(test).mp3", { headers: { range: "bytes=2-4" } });
  assert.deepEqual([part.status, part.text, part.headers["content-range"]], [206, "234", "bytes 2-4/10"]);
  assert.equal((await call("/music/low%20fi%20(test).mp3", { headers: { range: "bytes=50-" } })).status, 416);
  for (const url of ["/music/..%2f..%2f..%2fsecret.mp3", "/art/..%2FMusic%2Fnotes.txt", "/music/notes.txt",
    "/music/link.mp3", "/music/%00.mp3", "/music/%zz.mp3", "/art/%2Fetc%2Fhosts"]) {
    assert.ok([400, 404].includes((await call(url)).status), url);
  }
  assert.equal((await call("/../server.mjs")).status, 404);
});

test("refuses unsafe scene ids and symlinked scenes", async (t) => {
  const { call, root } = await start(t);
  for (const url of ["/api/scenes/..%2Fstory", "/api/scenes/DAILY"]) assert.equal((await call(url)).status, 400, url);
  assert.equal((await call("/api/scenes/linked")).status, 404);
  assert.equal((await call("/api/scenes/linked", { method: "PUT", body: { text: "x", version: null } })).status, 404);
  assert.equal(await fs.readFile(path.join(root, "secret.mp3"), "utf8"), "secret");
});

test("refuses other hosts, origins and cross-site writes", async (t) => {
  const { call, file } = await start(t);
  assert.equal((await call("/api/scenes", { headers: { host: "evil.example" } })).status, 403);
  assert.equal((await call("/api/scenes", { headers: { origin: "http://evil.example" } })).status, 403);
  const body = { text: "x" };
  assert.equal((await call("/api/scenes/daily", { method: "PUT", body, headers: { "x-story-editor": "0" } })).status, 403);
  assert.equal(await file("Story/scenes/daily.scene"), scene);
  assert.equal((await call("/api/parse", { method: "POST", body: "nope" })).status, 400);
  assert.equal((await call("/api/parse", { method: "POST", body: { text: "a".repeat(1100000) } })).status, 413);
});

test("a scene opens without the tool, and only a listed one is recreated", async (t) => {
  const { call, resources } = await start(t, { parse: () => { throw new Error("boom"); } });
  const read = await call("/api/scenes/daily");
  assert.deepEqual([read.status, read.json.nodeLines], [200, null]);
  const stray = await call("/api/scenes/stray", { method: "PUT", body: { text: "A.\n", version: null } });
  assert.equal(stray.status, 404);
  await assert.rejects(fs.stat(path.join(resources, "Story/scenes/stray.scene")));
});

test("a map with two storyMoods is left alone", async (t) => {
  const { call, file, resources } = await start(t);
  const map = '{"storyMoods": {}, "storyMoods": {}, "tracks": {"a": {"file": "a.mp3"}}}\n';
  await fs.writeFile(path.join(resources, "Music/music-map.json"), map);
  const answer = await call("/api/music", { method: "PUT", body: { version: hash(map), mood: "m", file: "a.mp3" } });
  assert.equal(answer.status, 500);
  assert.equal(await file("Music/music-map.json"), map);
});

test("a new scene takes the next free order of its kind", async (t) => {
  const { call, file } = await start(t);
  const add = async (id, kind) => {
    const made = await call("/api/scenes", { method: "POST", body: { id, kind, title: id } });
    assert.equal(made.status, 201, made.text);
    return /^order (\d+)$/m.exec(await file(`Story/scenes/${id}.scene`))?.[1] ?? "0";
  };
  // The fixture has one repeatable scene, without an order line.
  assert.equal(await add("second", "repeatable"), "1");
  assert.equal(await add("third", "repeatable"), "2");
  assert.equal(await add("finale", "ending"), "0");
  assert.deepEqual(JSON.parse(await file("Story/story.json")).order, ["daily", "second", "third", "finale"]);
});
