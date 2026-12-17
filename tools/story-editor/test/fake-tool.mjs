// Stands in for `narrative-tool` with the recorded outputs in fixtures/. It reads no scene text.

import { readFileSync } from "node:fs";
import { fakeNodeLines } from "./fake-node-lines.mjs";

const fixture = (name) => JSON.parse(readFileSync(new URL(`fixtures/${name}`, import.meta.url), "utf8"));

export function fakeTool(overrides = {}) {
  const calls = [];
  const tool = async (command, flags = [], input = "") => {
    calls.push({ command, flags, input });
    if (overrides[command]) return overrides[command](flags, input);
    if (command === "parse") {
      const title = /"(.*)"/.exec(input.split("\n")[0])?.[1] ?? "";
      return { ok: true, scene: { title, kind: "repeatable" }, problems: [], nodeLines: fakeNodeLines(input) };
    }
    if (command === "play") return fixture("play.json");
    if (command === "syntax") return fixture("syntax.json");
    throw new Error(`Unknown command ${command}`);
  };
  tool.calls = calls;
  return tool;
}
