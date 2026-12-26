import { spawn } from "node:child_process";
import { promises as fs } from "node:fs";

/** Opens the page in the browser without holding this process open. */
export function openPage(url) {
  spawn("open", [url], { stdio: "ignore", detached: true }).unref();
}

/** What a tool's `GET /api/identity` answers, so a second start can tell its own server from another one. */
export async function identity(app, root) {
  return { app, root: await fs.realpath(root).catch(() => root) };
}

/**
 * The port is taken. True when the listener is this tool, run from this checkout, so its page may be reopened. Otherwise
 * says what is known about it, and leaves it running.
 */
export async function isAlreadyRunning({ app, name, root, port, log = console.error }) {
  const wanted = await identity(app, root);
  const found = await fetch(`http://127.0.0.1:${port}/api/identity`, { signal: AbortSignal.timeout(2000), redirect: "error" })
    .then((response) => (response.ok ? response.json() : null)).catch(() => null);
  if (found?.app === wanted.app && found.root === wanted.root) return true;
  log(found?.app === wanted.app && typeof found.root === "string"
    ? `The ${name} is already running from another checkout: ${found.root}\nStop it there first, or use --port.`
    : `Port ${port} is used by another program, or by an older ${name}. Stop it first, or use --port.`);
  return false;
}
