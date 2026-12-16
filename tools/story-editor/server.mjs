#!/usr/bin/env node
// Local server for the story editor: the scene files, the app's art and music, and `narrative-tool` for parsing and
// playing. It binds to 127.0.0.1 only and never sends anything off this Mac. The contract is PROTOCOL.md.
//
//   node tools/story-editor/server.mjs [--port 4318] [--open]
//
// Node 20 or later, no dependencies.

import { createServer as createHTTPServer } from "node:http";
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { createReadStream, promises as fs } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { buildTool } from "./lib/tool.mjs";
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
  "/audio.mjs": "audio.mjs",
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
  let creating = Promise.resolve();

  const readJSON = async (file) => JSON.parse(await fs.readFile(path.join(resources, file), "utf8"));

  /** The path of an existing scene file that really is inside the scenes folder. */
  async function sceneFile(id) {
    if (!SCENE_ID.test(id)) throw new HTTPError(400, "A scene id is lower-case letters, digits and hyphens.");
    const file = path.join(await fs.realpath(scenesDirectory), `${id}.scene`);
    const stat = await fs.lstat(file).catch(() => null);
    if (!stat?.isFile()) throw new HTTPError(404, "No such scene.");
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
    const text = [
      `scene ${id} (${kind}) "${title.trim()}"`,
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
      const order = [...(story.order ?? []), id];
      const list = `"order": [${order.map((item) => JSON.stringify(item)).join(", ")}]`;
      // Only the order is rewritten, so the rest of story.json keeps its layout.
      const next = /"order"\s*:\s*\[[^\]]*\]/.test(storyText)
        ? storyText.replace(/"order"\s*:\s*\[[^\]]*\]/, () => list)
        : `${JSON.stringify({ ...story, order }, null, 2)}\n`;
      await writeAtomic(storyFile, next);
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
      // One at a time, so two new scenes can't drop each other from story.json.
      const created = creating.then(() => createScene(input));
      creating = created.catch(() => {});
      return send(response, await created, 201);
    }
    if (sceneRoute && request.method === "GET") {
      return send(response, { text: await fs.readFile(await sceneFile(sceneRoute[1]), "utf8") });
    }
    if (sceneRoute && request.method === "PUT") {
      const file = await sceneFile(sceneRoute[1]);
      const text = textOf(await jsonBody(request));
      await writeAtomic(file, text.endsWith("\n") ? text : `${text}\n`);
      // The file is saved whatever the tool says about it.
      const problems = await parseScene(text).then((parsed) => parsed.problems ?? [])
        .catch((error) => [{ line: 1, column: 1, severity: "warning", message: `Saved, not checked: ${error.message}` }]);
      return send(response, { problems });
    }
    if (route === "POST /api/parse") return send(response, await parseScene(textOf(await jsonBody(request))));
    if (route === "POST /api/play") {
      const input = await jsonBody(request);
      const flags = ["--facts", JSON.stringify(input.facts ?? {}), "--picks", JSON.stringify(input.picks ?? {})];
      if (Number.isSafeInteger(input.line) && input.line > 0) flags.push("--line", String(input.line));
      return send(response, await tool("play", flags, textOf(input)));
    }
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

export function listen(server, port, shouldOpen) {
  const url = `http://127.0.0.1:${port}/`;
  server.on("error", (error) => {
    if (error.code !== "EADDRINUSE") throw error;
    console.log(`Port ${port} is in use. The story editor may already be running at ${url}`);
    process.exit(1);
  });
  server.listen(port, "127.0.0.1", () => {
    console.log(`Story editor: ${url}  (scenes: PostureAnalysisApp/Resources/Story/scenes/, Ctrl-C to stop)`);
    if (shouldOpen) spawn("open", [url], { stdio: "ignore", detached: true }).unref();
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
