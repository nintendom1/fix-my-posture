import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { promises as fs } from "node:fs";
import { createServer } from "node:http";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { identity, isAlreadyRunning } from "../already-running.mjs";

const tools = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");

async function listening(t, handler) {
  const server = createServer(handler);
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  t.after(() => { server.closeAllConnections(); server.close(); });
  return server.address().port;
}

const answering = (value) => (request, response) => {
  response.writeHead(request.url === "/api/identity" ? 200 : 404, { "Content-Type": "application/json" });
  response.end(JSON.stringify(value));
};

async function check(port, root = tools) {
  const said = [];
  const running = await isAlreadyRunning({ app: "story-editor", name: "story editor", root, port, log: (line) => said.push(line) });
  return { running, said: said.join("\n") };
}

test("reopens the same tool from the same checkout, also through a symlink", async (t) => {
  const port = await listening(t, answering(await identity("story-editor", tools)));
  assert.deepEqual(await check(port), { running: true, said: "" });
  const directory = await fs.mkdtemp(path.join(os.tmpdir(), "already-running-"));
  t.after(() => fs.rm(directory, { recursive: true, force: true }));
  await fs.symlink(tools, path.join(directory, "link"));
  assert.equal((await check(port, path.join(directory, "link"))).running, true);
});

test("names the other checkout and does not reopen it", async (t) => {
  const port = await listening(t, answering({ app: "story-editor", root: "/somewhere/else" }));
  const { running, said } = await check(port);
  assert.equal(running, false);
  assert.match(said, /another checkout: \/somewhere\/else/);
});

test("does not take another program for the tool", async (t) => {
  for (const handler of [answering({ app: "fmp-replay", root: tools }), answering(null),
    (_, response) => response.end("<html>hello</html>"), (_, response) => response.writeHead(404).end()]) {
    const { running, said } = await check(await listening(t, handler));
    assert.equal(running, false);
    assert.match(said, /used by another program/);
  }
});

test("a listener that never answers does not hang the start", async (t) => {
  const port = await listening(t, () => {});
  assert.equal((await check(port)).running, false);
});

test("the replay viewer refuses a port another program has", async (t) => {
  const port = await listening(t, (_, response) => response.end("hello"));
  const child = spawn(process.execPath, [path.join(tools, "session-replay/server.mjs"), "--port", String(port)]);
  let said = "";
  child.stderr.on("data", (chunk) => { said += chunk; });
  const status = await new Promise((resolve) => child.on("close", resolve));
  assert.equal(status, 1);
  assert.match(said, /used by another program/);
});
