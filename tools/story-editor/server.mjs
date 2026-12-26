#!/usr/bin/env node
// Local server for the story editor: the scene files, the app's art and music, and `narrative-tool` for parsing and
// playing. It binds to 127.0.0.1 only and never sends anything off this Mac. The contract is PROTOCOL.md.
//
//   node tools/story-editor/server.mjs [--port 4318] [--open]
//
// Node 20 or later, no dependencies.

import { createServer as createHTTPServer } from "node:http";
import { createHash, randomUUID } from "node:crypto";
import { createReadStream, promises as fs } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { moodsIn, validMoodName, withStoryMood } from "./lib/music-map.mjs";
import { buildTool } from "./lib/tool.mjs";
import { identity, isAlreadyRunning, openPage } from "../lib/already-running.mjs";
import { makeID, usualPrefix } from "./public/lines.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
export const DEFAULT_PORT = 4318;
export const REPOSITORY_ROOT = path.resolve(here, "../..");
export const PLAYED_SCENES = ["first-run", "wipe-first", "wipe-again", "daily", "day-7"];
const KINDS = ["intro", "progression", "amnesia", "repeatable", "postWorkout", "ending"];
const SCENE_ID = /^[a-z0-9][a-z0-9-]{0,63}$/;
const MAX_BODY_BYTES = 1024 * 1024;
const STATIC = {
  "/": "index.html", "/app.js": "app.js", "/style.css": "style.css", "/lines.mjs": "lines.mjs",
  "/highlight.mjs": "highlight.mjs", "/layout.mjs": "layout.mjs", "/preview.mjs": "preview.mjs",
  "/audio.mjs": "audio.mjs", "/music.mjs": "music.mjs", "/faces.mjs": "faces.mjs",
};
const TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
  ".png": "image/png", ".jpg": "image/jpeg", ".mp3": "audio/mpeg", ".wav": "audio/wav", ".m4a": "audio/mp4",
};

class HTTPError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

function within(root, candidate) {
  const relative = path.relative(root, candidate);
  return relative !== "" && relative !== ".." && !relative.startsWith(`..${path.sep}`) && !path.isAbsolute(relative);
}

const versionOf = (text) => createHash("sha256").update(text).digest("hex");

async function writeAtomic(file, text) {
  const temporary = path.join(path.dirname(file), `.${path.basename(file)}-${randomUUID()}.tmp`);
  try {
    await fs.writeFile(temporary, text, { flag: "wx" });
    await fs.rename(temporary, file);
  } catch (error) {
    await fs.unlink(temporary).catch(() => {});
    throw error;
  }
}

export function createServer({ root = REPOSITORY_ROOT, tool }) {
  const resources = path.join(root, "PostureAnalysisApp/Resources");
  const storyFile = path.join(resources, "Story/story.json");
  const scenesDirectory = path.join(resources, "Story/scenes");
  const summaries = new Map();
  let writing = Promise.resolve();
  // One write at a time, so two new scenes can't drop each other from story.json and a version check still holds
  // when the file is written.
  const inTurn = (work) => {
    const done = writing.then(work);
    writing = done.catch(() => {});
    return done;
  };

  const readJSON = async (file) => JSON.parse(await fs.readFile(path.join(resources, file), "utf8"));

  /** Where a scene's file is or would be. `exists` is false when nothing is there; a link or folder is refused. */
  async function scenePath(id) {
    if (!SCENE_ID.test(id)) throw new HTTPError(400, "A scene id is lower-case letters, digits and hyphens.");
    const file = path.join(await fs.realpath(scenesDirectory), `${id}.scene`);
    const stat = await fs.lstat(file).catch(() => null);
    if (stat && !stat.isFile()) throw new HTTPError(404, "No such scene.");
    return { file, exists: Boolean(stat) };
  }

  /** The path of an existing scene file that really is inside the scenes folder. */
  async function sceneFile(id) {
    const { file, exists } = await scenePath(id);
    if (!exists) throw new HTTPError(404, "No such scene.");
    return file;
  }

  const parseScene = (text) => tool("parse", ["--story", storyFile], text);

  async function listScenes() {
    const order = (await readJSON("Story/story.json")).order ?? [];
    const names = await fs.readdir(scenesDirectory, { withFileTypes: true });
    const ids = names.filter((entry) => entry.isFile() && entry.name.endsWith(".scene"))
      .map((entry) => entry.name.slice(0, -".scene".length)).filter((id) => SCENE_ID.test(id));
    const rank = (id) => { const at = order.indexOf(id); return at < 0 ? order.length : at; };
    ids.sort((a, b) => rank(a) - rank(b) || a.localeCompare(b));
    return Promise.all(ids.map(async (id) => {
      const file = await sceneFile(id);
      const { mtimeMs, size } = await fs.stat(file);
      let summary = summaries.get(id);
      if (!summary || summary.stamp !== `${mtimeMs}:${size}`) {
        const parsed = await parseScene(await fs.readFile(file, "utf8")).catch(() => null);
        summary = { stamp: `${mtimeMs}:${size}`, title: parsed?.scene?.title || id, kind: parsed?.scene?.kind ?? "" };
        // A scene with errors has no parsed form, so it is asked for again next time.
        if (parsed?.scene) summaries.set(id, summary);
      }
      return { id, title: summary.title, kind: summary.kind, played: PLAYED_SCENES.includes(id) };
    }));
  }

  /**
   * The first `order` no scene of this kind has, as the parser reads them. Two scenes of one kind with the same order are
   * an error, and the app plays no story while there is one.
   */
  async function freeOrder(kind) {
    const names = await fs.readdir(scenesDirectory, { withFileTypes: true });
    const files = names.filter((entry) => entry.isFile() && entry.name.endsWith(".scene"));
    const parsed = await Promise.all(files.map(async ({ name }) =>
      parseScene(await fs.readFile(path.join(scenesDirectory, name), "utf8"))));
    const taken = new Set(parsed.filter(({ scene }) => scene?.kind === kind).map(({ scene }) => scene.order ?? 0));
    let order = 0;
    while (taken.has(order)) order += 1;
    return order;
  }

  async function createScene({ id, kind, title }) {
    if (typeof id !== "string" || !SCENE_ID.test(id)) {
      throw new HTTPError(400, "A scene id is lower-case letters, digits and hyphens.");
    }
    if (!KINDS.includes(kind)) throw new HTTPError(400, "Unknown scene kind.");
    if (typeof title !== "string" || !title.trim() || /["\r\n\\]/.test(title)) {
      throw new HTTPError(400, "A title is one line with no quotes or backslashes.");
    }
    const storyText = await fs.readFile(storyFile, "utf8");
    const story = JSON.parse(storyText);
    const used = new Set();
    const prefix = usualPrefix([], id);
    const tag = () => { const node = makeID(prefix, used); used.add(node); return `  #${node}`; };
    const order = await freeOrder(kind);
    const text = [
      `scene ${id} (${kind}) "${title.trim()}"`,
      ...(order ? [`order ${order}`] : []),
      "note: New scene, not played yet",
      "",
      `[gym shown focus 1; her shown normal]${tag()}`,
      `Her (smile): "Hello."${tag()}`,
      `[end]${tag()}`,
      "",
    ].join("\n");
    const target = path.join(await fs.realpath(scenesDirectory), `${id}.scene`);
    try { await fs.writeFile(target, text, { flag: "wx" }); }
    catch (error) {
      if (error.code === "EEXIST") throw new HTTPError(409, "A scene with that id already exists.");
      throw error;
    }
    if (!story.order?.includes(id)) {
      const sceneOrder = [...(story.order ?? []), id];
      const list = `"order": [${sceneOrder.map((item) => JSON.stringify(item)).join(", ")}]`;
      // Only the order is rewritten, so the rest of story.json keeps its layout.
      const next = /"order"\s*:\s*\[[^\]]*\]/.test(storyText)
        ? storyText.replace(/"order"\s*:\s*\[[^\]]*\]/, () => list)
        : `${JSON.stringify({ ...story, order: sceneOrder }, null, 2)}\n`;
      try {
        await writeAtomic(storyFile, next);
      } catch (error) {
        // A file that is not in the order would block a retry.
        await fs.unlink(target).catch(() => {});
        throw error;
      }
    }
    return { id, title: title.trim(), kind, played: false };
  }

  async function soundCues() {
    const presentation = await readJSON("Story/presentation.json");
    return (presentation.soundCues ?? []).map((cue) => (typeof cue === "string" ? { id: cue } : cue));
  }

  const mediaURL = (prefix, relative) => `/${prefix}/${relative.split("/").map(encodeURIComponent).join("/")}`;

  async function assets() {
    const [presentation, story, art, music] = await Promise.all([
      readJSON("Story/presentation.json"), readJSON("Story/story.json"),
      readJSON("Art/manifest.json"), readJSON("Music/music-map.json"),
    ]);
    const moods = {};
    const moodGains = {};
    for (const [mood, file] of Object.entries(music.storyMoods ?? {})) {
      const name = typeof file === "string" ? file : file?.file ?? null;
      moods[mood] = name ? mediaURL("music", name) : null;
      moodGains[mood] = Object.values(music.tracks ?? {}).find((track) => track.file === name)?.gainDb ?? 0;
    }
    const sprite = (set) => ({
      base: mediaURL("art", `Sprites/${set}/base.png`),
      faces: Object.fromEntries(art.expressions.map((e) => [e, mediaURL("art", `Sprites/${set}/face-${e}.png`)])),
    });
    const cues = Object.fromEntries((await soundCues())
      .map((cue) => [cue.id, cue.file ? mediaURL("music", cue.file) : null]));
    return {
      presentation,
      speakerNames: story.speakerNames ?? { me: "Me" },
      moods,
      moodGains,
      cues,
      sprites: { full: sprite("full"), chibi: sprite("chibi") },
      backdrops: { gym: mediaURL("art", "Backdrops/gym.jpg"), gymBlur: mediaURL("art", "Backdrops/gym-blur.jpg") },
    };
  }

  const musicFile = path.join(resources, "Music/music-map.json");

  async function music() {
    const text = await fs.readFile(musicFile, "utf8");
    const map = JSON.parse(text);
    const usage = {};
    for (const entry of await fs.readdir(scenesDirectory, { withFileTypes: true })) {
      if (!entry.isFile() || !entry.name.endsWith(".scene")) continue;
      for (const mood of moodsIn(await fs.readFile(path.join(scenesDirectory, entry.name), "utf8"))) {
        (usage[mood] ??= []).push(entry.name.slice(0, -".scene".length));
      }
    }
    for (const scenes of Object.values(usage)) scenes.sort();
    return {
      version: versionOf(text),
      moods: map.storyMoods ?? {},
      usage,
      tracks: Object.entries(map.tracks ?? {}).map(([key, { file, gainDb, loops, seconds }]) =>
        ({ key, file, gainDb, loops, seconds, url: mediaURL("music", file) })),
      unused: (map.unusedSources ?? []).map((file) => ({ file, url: mediaURL("music", file) })),
    };
  }

  /** Gives `mood` the track `file`, adding the mood when it is new. */
  async function setMood({ version, mood, file }) {
    if (!validMoodName(mood)) {
      throw new HTTPError(400, "A mood is lower-case letters, digits, '.', '_' and '-', and not silence or keep.");
    }
    const text = await fs.readFile(musicFile, "utf8");
    if (version !== versionOf(text)) throw new HTTPError(409, "music-map.json changed on disk.");
    // The app plays a mood only through a measured track.
    if (!Object.values(JSON.parse(text).tracks ?? {}).some((track) => track.file === file)) {
      throw new HTTPError(400, "Not a track in music-map.json.");
    }
    const next = withStoryMood(text, mood, file);
    // A repeated `storyMoods` key would leave the rewritten one ignored by every reader.
    if (JSON.parse(next).storyMoods?.[mood] !== file) {
      throw new HTTPError(500, "music-map.json was not changed: it has more than one storyMoods.");
    }
    await writeAtomic(musicFile, next);
  }

  async function syntax() {
    const [table, art, music, cues] = await Promise.all([
      tool("syntax"), readJSON("Art/manifest.json"), readJSON("Music/music-map.json"), soundCues(),
    ]);
    return { ...table, expressions: art.expressions, moods: Object.keys(music.storyMoods ?? {}),
      cues: cues.map((cue) => cue.id) };
  }

  async function media(request, response, base, encoded) {
    let relative;
    try { relative = decodeURIComponent(encoded); } catch { throw new HTTPError(400, "Bad path."); }
    const type = TYPES[path.extname(relative).toLowerCase()];
    const directory = await fs.realpath(path.join(resources, base));
    const file = path.resolve(directory, relative);
    if (!type || relative.includes("\0") || !within(directory, file)) throw new HTTPError(404, "Not found.");
    const real = await fs.realpath(file).catch(() => null);
    if (!real || !within(directory, real)) throw new HTTPError(404, "Not found.");
    const { size } = await fs.stat(real);
    const headers = { "Content-Type": type, "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
      "Accept-Ranges": "bytes" };
    const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.range ?? "");
    let start = 0;
    let end = size - 1;
    if (range && (range[1] || range[2])) {
      start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
      if (range[1] && range[2]) end = Math.min(end, Number(range[2]));
      if (start > end) {
        response.writeHead(416, { "Content-Range": `bytes */${size}` });
        return response.end();
      }
      response.writeHead(206, { ...headers, "Content-Range": `bytes ${start}-${end}/${size}`,
        "Content-Length": end - start + 1 });
    } else {
      response.writeHead(200, { ...headers, "Content-Length": size });
    }
    createReadStream(real, { start, end }).on("error", () => response.destroy()).pipe(response);
  }

  async function jsonBody(request) {
    const chunks = [];
    let size = 0;
    for await (const chunk of request) {
      size += chunk.length;
      if (size <= MAX_BODY_BYTES) chunks.push(chunk);
    }
    if (size > MAX_BODY_BYTES) throw new HTTPError(413, "Too large.");
    let value;
    try { value = JSON.parse(Buffer.concat(chunks).toString("utf8")); } catch { throw new HTTPError(400, "Bad JSON."); }
    if (!value || typeof value !== "object" || Array.isArray(value)) throw new HTTPError(400, "Bad JSON.");
    return value;
  }

  function textOf(input) {
    if (typeof input.text !== "string") throw new HTTPError(400, "Missing text.");
    return input.text;
  }

  async function handle(request, response) {
    const host = request.headers.host ?? "";
    // Only this Mac may call; a page elsewhere can't reach the server through DNS rebinding or a cross-site request.
    if (!/^(127\.0\.0\.1|localhost)(:\d+)?$/.test(host)) throw new HTTPError(403, "Forbidden host.");
    const origin = request.headers.origin;
    if (origin && origin !== `http://${host}`) throw new HTTPError(403, "Forbidden origin.");
    const writes = request.method === "POST" || request.method === "PUT";
    if (writes && request.headers["x-story-editor"] !== "1") throw new HTTPError(403, "Missing X-Story-Editor header.");
    const url = new URL(request.url, `http://${host}`);
    const route = `${request.method} ${url.pathname}`;
    const sceneRoute = /^\/api\/scenes\/([^/]+)$/.exec(url.pathname);
    const mediaRoute = /^\/(art|music)\/(.+)$/.exec(url.pathname);

    if (request.method === "GET" && Object.hasOwn(STATIC, url.pathname)) {
      const file = STATIC[url.pathname];
      response.writeHead(200, {
        "Content-Type": TYPES[path.extname(file)], "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
        "Content-Security-Policy": "default-src 'self'; img-src 'self' data:",
      });
      return response.end(await fs.readFile(path.join(here, "public", file)));
    }
    if (request.method === "GET" && mediaRoute) {
      return media(request, response, mediaRoute[1] === "art" ? "Art" : "Music", mediaRoute[2]);
    }
    if (route === "GET /api/scenes") return send(response, await listScenes());
    if (route === "POST /api/scenes") {
      const input = await jsonBody(request);
      return send(response, await inTurn(() => createScene(input)), 201);
    }
    if (sceneRoute && request.method === "GET") {
      const text = await fs.readFile(await sceneFile(sceneRoute[1]), "utf8");
      // A scene opens even when the tool fails.
      const parsed = await parseScene(text.replace(/\r\n?/g, "\n")).catch(() => null);
      return send(response, { text, version: versionOf(text), nodeLines: parsed?.nodeLines ?? null });
    }
    if (sceneRoute && request.method === "PUT") {
      const input = await jsonBody(request);
      const text = textOf(input);
      if (input.version !== null && typeof input.version !== "string") throw new HTTPError(400, "Missing version.");
      const content = text.endsWith("\n") ? text : `${text}\n`;
      const conflict = await inTurn(async () => {
        const { file, exists } = await scenePath(sceneRoute[1]);
        const onDisk = exists ? versionOf(await fs.readFile(file, "utf8")) : null;
        // `null` says the writer knows the file is gone and wants it back.
        if (onDisk !== input.version) return { version: onDisk };
        // Only a listed scene is brought back; a new one goes through POST.
        if (!exists && !(await readJSON("Story/story.json")).order?.includes(sceneRoute[1])) {
          throw new HTTPError(404, "No such scene in story.json's order.");
        }
        await writeAtomic(file, content);
        return null;
      });
      if (conflict) {
        const error = conflict.version === null ? "The file was deleted on disk." : "The file changed on disk.";
        return send(response, { error, ...conflict }, 409);
      }
      // The file is saved whatever the tool says about it.
      const problems = await parseScene(text).then((parsed) => parsed.problems ?? [])
        .catch((error) => [{ line: 1, column: 1, severity: "warning", message: `Saved, not checked: ${error.message}` }]);
      return send(response, { problems, version: versionOf(content) });
    }
    if (route === "POST /api/parse") return send(response, await parseScene(textOf(await jsonBody(request))));
    if (route === "POST /api/play") {
      const input = await jsonBody(request);
      const flags = ["--facts", JSON.stringify(input.facts ?? {}), "--picks", JSON.stringify(input.picks ?? {})];
      if (Number.isSafeInteger(input.line) && input.line > 0) flags.push("--line", String(input.line));
      return send(response, await tool("play", flags, textOf(input)));
    }
    if (route === "GET /api/music") return send(response, await music());
    if (route === "PUT /api/music") {
      const input = await jsonBody(request);
      await inTurn(() => setMood(input));
      // The map is written by now, so failing to read it back is not a failed save.
      return send(response, await music().catch(() => ({ saved: true })));
    }
    if (route === "GET /api/identity") return send(response, await identity("story-editor", root));
    if (route === "GET /api/syntax") return send(response, await syntax());
    if (route === "GET /api/assets") return send(response, await assets());
    throw new HTTPError(404, "Not found.");
  }

  function send(response, value, status = 200) {
    response.writeHead(status, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff" });
    response.end(JSON.stringify(value));
  }

  return createHTTPServer((request, response) => {
    handle(request, response).catch((error) => {
      if (response.headersSent) return response.destroy();
      send(response, { error: error.message }, error.status ?? 500);
    });
  });
}

export function listen(server, port, shouldOpen, root = REPOSITORY_ROOT) {
  const url = `http://127.0.0.1:${port}/`;
  server.on("error", async (error) => {
    if (error.code !== "EADDRINUSE") throw error;
    if (!await isAlreadyRunning({ app: "story-editor", name: "story editor", root, port })) process.exit(1);
    console.log(`The story editor is already running at ${url}`);
    if (shouldOpen) openPage(url);
    process.exit(0);
  });
  server.listen(port, "127.0.0.1", () => {
    console.log(`Story editor: ${url}  (scenes: PostureAnalysisApp/Resources/Story/scenes/, Ctrl-C to stop)`);
    if (shouldOpen) openPage(url);
  });
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const at = args.indexOf("--port");
  const port = at >= 0 ? Number(args[at + 1]) : DEFAULT_PORT;
  console.log("Building narrative-tool…");
  const tool = await buildTool(REPOSITORY_ROOT).catch((error) => {
    console.error(error.message);
    process.exit(1);
  });
  listen(createServer({ tool }), port, args.includes("--open"));
}
