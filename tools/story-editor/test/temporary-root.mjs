// A throwaway repository root: synthetic story files and media, so tests never write to the real scenes.

import { readFileSync, promises as fs } from "node:fs";
import os from "node:os";
import path from "node:path";

export const scene = readFileSync(new URL("fixtures/daily.scene", import.meta.url), "utf8");

export const presentation = JSON.parse(readFileSync(
  new URL("../../../PostureAnalysisApp/Resources/Story/presentation.json", import.meta.url), "utf8"));

export async function temporaryRoot() {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), "story-editor-"));
  const resources = path.join(root, "PostureAnalysisApp/Resources");
  const write = async (file, content) => {
    await fs.mkdir(path.dirname(path.join(resources, file)), { recursive: true });
    await fs.writeFile(path.join(resources, file), typeof content === "string" ? content : JSON.stringify(content));
  };
  await write("Story/story.json",
    '{\n  "order": ["daily"],\n  "speakerNames": {"me": "Me", "companion": null},\n  "flags": []\n}\n');
  await write("Story/presentation.json", { ...presentation, soundCues: ["chime"] });
  await write("Story/scenes/daily.scene", scene);
  await write("Art/manifest.json", { expressions: ["normal", "smile"] });
  await write("Art/Backdrops/gym.jpg", "gym");
  await write("Music/music-map.json", {
    storyMoods: { meeting: "low fi (test).mp3", silence: null },
    tracks: { low: { file: "low fi (test).mp3", gainDb: -12 } },
  });
  await write("Music/low fi (test).mp3", "0123456789");
  await write("Music/notes.txt", "private");
  await fs.writeFile(path.join(root, "secret.mp3"), "secret");
  await fs.symlink(path.join(root, "secret.mp3"), path.join(resources, "Music/link.mp3"));
  await fs.symlink(path.join(root, "secret.mp3"), path.join(resources, "Story/scenes/linked.scene"));
  return { root, resources };
}
