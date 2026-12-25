import assert from "node:assert/strict";
import test from "node:test";
import * as layout from "../public/layout.mjs";
import { readFileSync } from "node:fs";
import { presentation as p } from "./temporary-root.mjs";

const close = (actual, expected) => assert.ok(Math.abs(actual - expected) < 0.001, `${actual} is not ${expected}`);
const sprite = (values) => ({ visible: true, x: 0, y: 0, scale: 1, blur: 0, ...values });

test("the floor and her frame match StoryStagingMath on the iPhone 15 Pro", () => {
  assert.equal(layout.dialogueHeight(p), 170);
  assert.equal(layout.floorBottomPadding(p), 42);
  assert.equal(layout.floorTop(p), 628);
  const frame = layout.spriteFrame(p, 0.5);
  const height = Math.min(852 * 0.66, ((628 - 59) / 2 + 32) / (1 - 0.43));
  close(frame.height, height);
  close(frame.width, height / 2);
  close(frame.y + frame.height, 628 + 32);
  close(frame.x, (393 - height / 2) / 2);
});

test("slides, zoom, focus and presence", () => {
  close(layout.offset(p, sprite({ x: -2, y: 1 })).x, -393 * 0.35);
  close(layout.offset(p, sprite({ y: 1 })).y, 852 * 0.66 + 24);
  assert.equal(layout.isPresent(sprite({ y: 1 })), false);
  assert.equal(layout.zoom(p, sprite({ scale: 0.5 }), "none"), 1);
  assert.equal(layout.zoom(p, sprite({}), "zoomToFace"), 1.6);
  close(layout.effectiveFocus(p, { focus: 1, blur: 6 }), 0.5);
  assert.equal(layout.effectiveFocus(p, { focus: 1, blur: 20 }), 0);
});

test("stage timings", () => {
  assert.equal(layout.playSeconds(p, { effect: "none", duration: 0 }), 0.05);
  assert.equal(layout.playSeconds(p, { effect: "dissolve", duration: 0 }), 0.6);
  assert.equal(layout.playSeconds(p, { effect: "zoomToFace", duration: 1.2 }), 1.2);
  assert.equal(layout.presenceSeconds(p, { effect: "none", duration: 0 }), 0.3);
});

test("the numbers come from presentation.json", () => {
  const changed = structuredClone(p);
  changed.dialogue.baseHeight = 100;
  changed.sprite.hiddenExtra = 0;
  assert.equal(layout.floorTop(changed), 698);
  close(layout.offset(changed, sprite({ y: 1 })).y, 852 * 0.66);
});

// The same rectangles StoryLayoutTests.swift checks, so the preview and the app agree on the phone layout.
test("the phone layout matches the file the Swift test reads", () => {
  const file = JSON.parse(readFileSync(new URL("fixtures/phone-story-layout.json", import.meta.url), "utf8"));
  for (const item of file.cases) {
    const q = structuredClone(p);
    q.screen = { width: item.width, height: item.height, safeTop: item.safeTop, safeBottom: item.safeBottom };
    const top = layout.floorTop(q);
    close(layout.dialogueHeight(q), item.text.height);
    close(top, item.ground.y);
    close(item.height - top, item.ground.height);
    close(top + q.dialogue.floorTopPadding, item.text.y);
    close(top - file.controlsGap - file.controlsHeight, item.controls.y);
    const frame = layout.spriteFrame(q, item.spriteAspect);
    for (const key of ["x", "y", "width", "height"]) close(frame[key], item.sprite[key]);
  }
});
