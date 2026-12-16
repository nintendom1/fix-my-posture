// The editor with the fake tool on a throwaway copy of the story, for looking at the page without Swift.
//   node tools/story-editor/test/serve-fake.mjs [port]

import { promises as fs } from "node:fs";
import os from "node:os";
import path from "node:path";
import { createServer, listen, REPOSITORY_ROOT } from "../server.mjs";
import { fakeTool } from "./fake-tool.mjs";

const real = path.join(REPOSITORY_ROOT, "PostureAnalysisApp/Resources");
const root = await fs.mkdtemp(path.join(os.tmpdir(), "story-editor-fake-"));
const resources = path.join(root, "PostureAnalysisApp/Resources");
await fs.mkdir(resources, { recursive: true });
for (const folder of ["Art", "Music", "Story"]) {
  await fs.cp(path.join(real, folder), path.join(resources, folder), { recursive: true });
}
await fs.copyFile(new URL("fixtures/daily.scene", import.meta.url), path.join(resources, "Story/scenes/daily.scene"));
console.log(`Throwaway root: ${root}`);
listen(createServer({ root, tool: fakeTool() }), Number(process.argv[2] ?? 4319), false);
