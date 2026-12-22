// `StoryStagingMath` (StoryStagingMath.swift) for the preview. Every number comes from presentation.json (`p`).

export const initialStage = {
  backdrop: { visible: true, focus: 0, blur: 0, scale: 1 },
  sprite: { art: "full", visible: false, expression: "normal", x: 0, y: 0, scale: 1, blur: 0 },
};

const clamp = (value, low, high) => Math.min(Math.max(value, low), high);

export function dialogueHeight(p) {
  return Math.min(p.dialogue.baseHeight, p.screen.height * p.dialogue.maximumShare);
}

export function floorBottomPadding(p) {
  return Math.max(p.screen.safeBottom, p.dialogue.floorBottomMinimum) + p.dialogue.floorBottomExtra;
}

export function floorTop(p) {
  return p.screen.height - floorBottomPadding(p) - dialogueHeight(p) - p.dialogue.floorTopPadding;
}

/** Her frame: eyes halfway between the safe top and the floor, bottom edge hidden below the floor's top. */
export function spriteFrame(p, aspect) {
  const top = floorTop(p);
  const safeTop = Math.max(p.screen.safeTop, p.dialogue.floorTopPadding);
  const centered = ((top - safeTop) / 2 + p.sprite.cutOverlap) / (1 - p.sprite.faceAnchor.y);
  const height = Math.max(0, Math.min(p.screen.height * p.sprite.heightShare, centered));
  const width = height * aspect;
  return { x: (p.screen.width - width) / 2, y: top + p.sprite.cutOverlap - height, width, height };
}

export const isPresent = (sprite) => sprite.visible && sprite.y < 1;

export function offset(p, sprite) {
  const height = p.screen.height * p.sprite.heightShare;
  return {
    x: clamp(sprite.x, -1, 1) * p.screen.width * p.sprite.horizontalTravelShare,
    y: clamp(sprite.y, 0, 1) * (height + p.sprite.hiddenExtra),
  };
}

export function zoom(p, sprite, effect) {
  return Math.max(sprite.scale, effect === "zoomToFace" ? p.sprite.zoomToFaceMinimumScale : 1);
}

export function effectiveFocus(p, backdrop) {
  return clamp(backdrop.focus, 0, 1) * (1 - clamp(backdrop.blur / p.backdrop.fullyBlurredAt, 0, 1));
}

/** How long a stage takes to draw, and so how long the next queued one waits. */
export function animationSeconds(p, step) {
  if (step.effect === "dissolve") return Math.max(step.duration, p.stage.dissolveMinimumSeconds);
  if (step.effect === "zoomToFace") return Math.max(step.duration, p.stage.zoomToFaceMinimumSeconds);
  return step.duration;
}

export const playSeconds = (p, step) => Math.max(animationSeconds(p, step), p.stage.minimumSeconds);

export function presenceSeconds(p, step) {
  return Math.max(p.sprite.presenceSeconds, step.duration,
    step.effect === "dissolve" ? p.stage.dissolveMinimumSeconds : 0);
}
