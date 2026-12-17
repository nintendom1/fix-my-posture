// `narrative-tool`, the only parser and runtime. Built once, then run per request with the scene on stdin.

import { execFile } from "node:child_process";
import path from "node:path";

function run(command, args, { input, cwd, timeout }) {
  return new Promise((resolve, reject) => {
    const child = execFile(command, args, { cwd, timeout, maxBuffer: 32 * 1024 * 1024 }, (error, stdout, stderr) => {
      if (error) reject(new Error(`${path.basename(command)} failed: ${stderr.trim().slice(-2000) || error.message}`));
      else resolve(stdout);
    });
    child.stdin.on("error", () => {});
    child.stdin.end(input ?? "");
  });
}

export async function buildTool(root) {
  const args = ["build", "--package-path", "Packages/Narrative", "-c", "release", "--product", "narrative-tool"];
  await run("swift", args, { cwd: root, timeout: 600_000 });
  const binPath = (await run("swift", [...args, "--show-bin-path"], { cwd: root, timeout: 60_000 })).trim();
  const binary = path.join(binPath, "narrative-tool");
  return async (command, flags = [], input = "") =>
    JSON.parse(await run(binary, [command, ...flags], { input, cwd: root, timeout: 20_000 }));
}
