// Every number the preview shares with the app comes from presentation.json: change the file, and the preview's layout
// and timing change with it.

import assert from "node:assert/strict";
import { promises as fs } from "node:fs";
import path from "node:path";
import test from "node:test";
import * as layout from "../public/layout.mjs";
import { Preview } from "../public/preview.mjs";
import { createServer } from "../server.mjs";
import { presentation as shipped, temporaryRoot } from "./temporary-root.mjs";

/** Just enough DOM for `Preview`. */
function element() {
  return {
    style: {}, children: [], textContent: "",
    append(...nodes) { this.children.push(...nodes); },
    remove() {}, setAttribute() {}, animate: () => ({ finished: Promise.resolve() }), getBoundingClientRect() {},
  };
}

async function served(values) {
  const { root, resources } = await temporaryRoot();
  await fs.writeFile(path.join(resources, "Story/presentation.json"), JSON.stringify(values));
  const server = createServer({ root, tool: async () => ({}) });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  try {
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api/assets`);
    return await response.json();
  } finally {
    server.close();
    await fs.rm(root, { recursive: true, force: true });
  }
}

/** Draws one narration box into a fake page and reads back what was laid out and how fast it types. */
async function drawn(assets) {
  let now = 0;
  const frames = [];
  const globals = {
    document: { createElement: element },
    Image: class { naturalWidth = 500; naturalHeight = 1000; decode() { return Promise.resolve(); } },
    requestAnimationFrame: (tick) => frames.push(tick),
  };
  Object.assign(globalThis, globals);
  const clock = performance.now;
  performance.now = () => now;
  try {
    const screen = element();
    const preview = new Preview(screen, assets);
    const stage = { backdrop: { ...layout.initialStage.backdrop },
      sprite: { ...layout.initialStage.sprite, visible: true } };
    await preview.show([{ kind: "line", text: "x".repeat(500), speaker: null, stage, transitions: [] }], 0,
      { play: true });
    await new Promise((resolve) => setImmediate(resolve));
    now = 1000;
    frames.pop()(now);
    const typed = preview.content.children[0].children[0].children[0].textContent.length;
    const { left, top, width, height, transformOrigin } = preview.frame.style;
    return {
      screen: [screen.style.width, screen.style.height],
      floor: [preview.floor.style.paddingTop, preview.floor.style.paddingBottom, preview.content.style.minHeight],
      frame: [left, top, width, height, transformOrigin],
      typed,
    };
  } finally {
    performance.now = clock;
    for (const name of Object.keys(globals)) delete globalThis[name];
  }
}

test("a changed presentation.json changes the preview's layout and typing", async () => {
  const before = await drawn(await served(shipped));
  const changed = structuredClone(shipped);
  changed.screen = { width: 430, height: 932, safeTop: 62, safeBottom: 40 };
  changed.dialogue.baseHeight = 140;
  changed.dialogue.floorTopPadding = 20;
  changed.sprite.faceAnchor = { x: 0.4, y: 0.3 };
  changed.text.charactersPerSecond.normal = 100;
  const after = await drawn(await served(changed));

  assert.deepEqual(before.screen, ["393px", "852px"]);
  assert.deepEqual(after.screen, ["430px", "932px"]);
  assert.deepEqual(before.floor, ["12px", "42px", "170px"]);
  assert.deepEqual(after.floor, ["20px", "48px", "140px"]);
  assert.notDeepEqual(after.frame, before.frame);
  assert.equal(after.frame[4], "40% 30%");
  assert.equal(before.typed, 45);
  assert.equal(after.typed, 100);
});

test("every layout and timing number follows the file", () => {
  const step = (effect) => ({ effect, duration: 0 });
  const sprite = { visible: true, x: 1, y: 1, scale: 1 };
  const everything = (p) => [
    layout.dialogueHeight(p), layout.floorBottomPadding(p), layout.floorTop(p), layout.spriteFrame(p, 0.5),
    layout.offset(p, sprite), layout.zoom(p, sprite, "zoomToFace"), layout.effectiveFocus(p, { focus: 1, blur: 6 }),
    layout.playSeconds(p, step("none")), layout.playSeconds(p, step("dissolve")),
    layout.playSeconds(p, step("zoomToFace")), layout.presenceSeconds(p, step("none")),
  ];
  // Each entry is a value that must show up somewhere in the layout once it changes.
  const changes = {
    screen: { width: 500, height: 700, safeTop: 90, safeBottom: 60 },
    sprite: { heightShare: 0.3, horizontalTravelShare: 0.1, cutOverlap: 50, zoomToFaceMinimumScale: 2,
      presenceSeconds: 0.9, hiddenExtra: 70 },
    dialogue: { baseHeight: 100, maximumShare: 0.1, floorTopPadding: 30, floorBottomMinimum: 50,
      floorBottomExtra: 20 },
    stage: { minimumSeconds: 0.3, dissolveMinimumSeconds: 1.5, zoomToFaceMinimumSeconds: 2.5 },
    backdrop: { fullyBlurredAt: 24 },
  };
  for (const [group, values] of Object.entries(changes)) {
    for (const [key, value] of Object.entries(values)) {
      const changed = structuredClone(shipped);
      changed[group][key] = value;
      assert.notDeepEqual(everything(changed), everything(shipped), `${group}.${key}`);
    }
  }
});

test("the stylesheet does not fix the phone's size", async () => {
  const css = await fs.readFile(new URL("../public/style.css", import.meta.url), "utf8");
  const rules = css.split("}").filter((rule) => /#phone\s*\{|#screen\s*\{/.test(rule)).join("}");
  assert.doesNotMatch(rules, /(^|[\s;{])(width|height):/);
});
