import assert from "node:assert/strict";
import { promises as fs } from "node:fs";
import { request as httpRequest } from "node:http";
import path from "node:path";
import test from "node:test";
import { createServer } from "../server.mjs";
import { fakeTool } from "./fake-tool.mjs";
import { scene, temporaryRoot } from "./temporary-root.mjs";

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
  assert.equal((await call("/api/scenes/daily")).json.text, scene);
  assert.equal((await call("/api/scenes/missing")).status, 404);
});

test("saves even when the scene has errors or the tool fails", async (t) => {
  const problem = { line: 1, column: 1, severity: "error", message: "bad" };
  let fail = false;
  const { call, file, resources } = await start(t, {
    parse: () => { if (fail) throw new Error("boom"); return { ok: false, scene: null, problems: [problem] }; },
  });
  const saved = await call("/api/scenes/daily", { method: "PUT", body: { text: "oops" } });
  assert.deepEqual(saved.json.problems, [problem]);
  assert.equal(await file("Story/scenes/daily.scene"), "oops\n");
  fail = true;
  const unchecked = await call("/api/scenes/daily", { method: "PUT", body: { text: "again\n" } });
  assert.equal(unchecked.status, 200);
  assert.equal(unchecked.json.problems[0].severity, "warning");
  assert.equal(await file("Story/scenes/daily.scene"), "again\n");
  assert.deepEqual((await fs.readdir(path.join(resources, "Story/scenes"))).sort(), ["daily.scene", "linked.scene"]);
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
  assert.equal((await call("/api/scenes/linked", { method: "PUT", body: { text: "x" } })).status, 404);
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
