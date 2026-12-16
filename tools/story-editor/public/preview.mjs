// Draws one box of the played scene the way StoryPlayerView does. It gets boxes from `play`; it never reads a scene.

import * as layout from "./layout.mjs";

function element(tag, className, parent) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  parent?.append(node);
  return node;
}

export class Preview {
  constructor(screen, assets) {
    this.assets = assets;
    this.p = assets.presentation;
    this.token = 0;
    this.expression = null;
    this.images = new Map();
    const { width, height } = this.p.screen;
    screen.style.width = `${width}px`;
    screen.style.height = `${height}px`;
    screen.textContent = "";

    this.stage = element("div", "stage", screen);
    element("div", "veil", this.stage);
    this.gym = element("div", "gym placeholderGym", this.stage);
    this.blurred = element("img", "", this.gym);
    this.sharp = element("img", "", this.gym);
    element("div", "wash", this.gym);
    this.blurred.src = assets.backdrops.gymBlur;
    this.sharp.src = assets.backdrops.gym;
    this.frame = element("div", "spriteFrame", this.stage);
    this.presence = element("div", "presence", this.frame);
    this.body = element("div", "spriteBody", this.presence);
    this.base = element("img", "", this.body);
    this.faces = element("div", "", this.body);
    for (const image of [this.blurred, this.sharp, this.base]) image.alt = "";
    this.flare = element("div", "flare", this.stage);

    this.floor = element("div", "floor", screen);
    this.floor.style.paddingTop = `${this.p.dialogue.floorTopPadding}px`;
    this.floor.style.paddingBottom = `${layout.floorBottomPadding(this.p)}px`;
    const controls = element("div", "controls", this.floor);
    controls.setAttribute("aria-hidden", "true");
    for (const symbol of ["✕", "", "»", "◔", "❝", "›|"]) {
      const button = element("span", symbol ? "" : "spacer", controls);
      button.textContent = symbol;
    }
    this.content = element("div", "", this.floor);
    this.content.style.minHeight = `${layout.dialogueHeight(this.p)}px`;
    this.chips = element("div", "chips", screen);

    for (const art of Object.values(assets.sprites)) {
      for (const url of [art.base, ...Object.values(art.faces)]) this.load(url);
    }
    this.apply(layout.initialStage, { instant: true });
    this.dialogue(null);
  }

  load(url) {
    if (!this.images.has(url)) {
      const image = new Image();
      image.src = url;
      this.images.set(url, image.decode().then(() => image, () => image));
    }
    return this.images.get(url);
  }

  /** Moves the drawn stage to `step`. */
  apply(step, { instant = false, expression = step.sprite.expression } = {}) {
    const { backdrop, sprite } = step;
    const effect = instant ? "none" : step.effect ?? "none";
    const seconds = instant ? 0 : layout.animationSeconds(this.p, { effect, duration: step.duration ?? 0 });
    const easing = effect === "dissolve" || effect === "zoomToFace" ? "ease-in-out" : "ease-out";
    for (const node of [this.gym, this.blurred, this.sharp, this.frame, this.body]) {
      node.style.transitionDuration = `${seconds}s`;
      node.style.transitionTimingFunction = easing;
    }
    this.presence.style.transitionDuration = instant ? "0s"
      : `${layout.presenceSeconds(this.p, { effect, duration: step.duration ?? 0 })}s`;

    this.gym.style.opacity = backdrop.visible ? 1 : 0;
    this.sharp.style.opacity = layout.effectiveFocus(this.p, backdrop);
    this.blurred.style.transform = this.sharp.style.transform = `scale(${backdrop.scale})`;

    const art = this.assets.sprites[sprite.art === "chibi" ? "chibi" : "full"];
    this.art = art;
    this.base.src = art.base;
    this.spriteState = { sprite, effect };
    this.place();
    this.load(art.base).then(() => this.place());

    const place = layout.offset(this.p, sprite);
    this.body.style.transform =
      `translate(${place.x}px, ${place.y}px) scale(${Math.min(sprite.scale, 1)})`;
    this.body.style.filter = `blur(${sprite.blur}px)`;
    const present = layout.isPresent(sprite);
    this.presence.style.opacity = present ? 1 : 0;
    this.presence.style.transform = `translateY(${present ? 0 : this.p.sprite.presenceSlide}px)`;
    this.face(expression, effect === "dissolve" ? seconds : 0);

    if (effect === "flare") {
      const length = Math.max(step.duration, 0.8) * 1000;
      this.flare.animate([{ opacity: 0 }, { opacity: 0.9, offset: 0.4 }, { opacity: 0 }], { duration: length });
    } else if (effect === "jolt") {
      this.stage.animate([0, 9, -9, 7, -5, 0].map((x, i) => ({
        transform: `translateX(${x}px)`, offset: [0, 40, 110, 180, 240, 290][i] / 290,
      })), { duration: 290 });
    }
  }

  place() {
    if (!this.spriteState) return;
    const { sprite, effect } = this.spriteState;
    this.load(this.art.base).then((image) => {
      if (this.spriteState.sprite !== sprite) return;
      const aspect = image.naturalHeight ? image.naturalWidth / image.naturalHeight : 1;
      const frame = layout.spriteFrame(this.p, aspect);
      Object.assign(this.frame.style, {
        left: `${frame.x}px`, top: `${frame.y}px`, width: `${frame.width}px`, height: `${frame.height}px`,
        transformOrigin: `${this.p.sprite.faceAnchor.x * 100}% ${this.p.sprite.faceAnchor.y * 100}%`,
        transform: `scale(${layout.zoom(this.p, sprite, effect)})`,
      });
    });
  }

  face(expression, seconds) {
    const url = this.art.faces[expression];
    if (url === this.expression) return;
    this.expression = url;
    const old = [...this.faces.children];
    if (url) {
      const image = element("img", "", this.faces);
      image.alt = "";
      image.src = url;
      if (seconds) image.animate([{ opacity: 0 }, { opacity: 1 }], { duration: seconds * 1000 });
    }
    for (const image of old) {
      if (!seconds) image.remove();
      else image.animate([{ opacity: 1 }, { opacity: 0 }], { duration: seconds * 1000, fill: "forwards" })
        .finished.then(() => image.remove(), () => {});
    }
  }

  /** The floor's content for a box; returns the element whose text types out, if it has one. */
  dialogue(box) {
    this.content.textContent = "";
    if (!box || box.text == null) return null;
    const narration = !box.speaker;
    const panel = element("div", `panel ${narration ? "narration" : "speech"}`, this.content);
    panel.style.height = `${layout.dialogueHeight(this.p)}px`;
    const name = box.speaker && this.assets.speakerNames[box.speaker];
    if (name) element("div", "speakerName", panel).textContent = name;
    return element("div", "lineText", panel);
  }

  workoutCard() {
    this.content.textContent = "";
    const card = element("div", "panel speech workoutCard", this.content);
    element("h4", "", card).textContent = "Workout";
    for (const label of ["Today's Session", "Quick Start", "Not today", "Never mind"]) {
      element("div", "", card).textContent = label;
    }
  }

  wait(seconds, token) {
    return new Promise((resolve) => setTimeout(() => resolve(token === this.token), seconds * 1000));
  }

  /**
   * Shows `boxes[index]`. With `play` it starts from the box before, runs the stage moves in between, then types the
   * line; otherwise it shows the finished frame.
   */
  async show(boxes, index, { play }) {
    const token = ++this.token;
    const box = boxes[index];
    const earlier = boxes.slice(0, index);
    const previous = earlier.at(-1);
    // A workout, wait or end box keeps the line before it on screen.
    const lineBox = box.text != null ? box : earlier.findLast((item) => item.text != null);
    this.chips.textContent = "";
    const chips = [
      box.kind === "wait" && `waits ${box.seconds}s`,
      box.kind === "end" && "end of scene",
      ...(box.sounds ?? []).map((cue) => `♪ ${cue}`),
    ].filter(Boolean);
    for (const label of chips) element("span", "", this.chips).textContent = label;
    const finalStage = box.stage;
    const expression = box.expression ?? finalStage.sprite.expression;

    if (play) {
      let steps = box.transitions ?? [];
      if (previous) this.apply(previous.stage, { instant: true, expression: previous.expression ?? undefined });
      else {
        // The opening stage shows at once, as in the app.
        this.apply(steps[0] ?? finalStage, { instant: true });
        steps = steps.slice(1);
      }
      this.dialogue(null);
      // The browser has to draw the starting frame before anything can move from it.
      this.stage.getBoundingClientRect();
      for (const step of steps) {
        this.apply(step);
        if (!await this.wait(layout.playSeconds(this.p, step), token)) return;
      }
      this.apply(finalStage, { instant: !steps.length && !previous, expression });
    } else {
      this.apply(finalStage, { instant: true, expression });
    }

    if (box.kind === "workout") return this.workoutCard();
    const target = this.dialogue(lineBox);
    if (!target) return;
    const typed = element("span", "", target);
    const rest = element("span", "rest", target);
    const characters = Array.from(lineBox.text);
    const reveal = (count) => {
      typed.textContent = characters.slice(0, count).join("");
      rest.textContent = characters.slice(count).join("");
    };
    if (!play || lineBox !== box) return reveal(characters.length);
    const speed = this.p.text.charactersPerSecond.normal;
    const start = performance.now();
    const tick = (now) => {
      if (token !== this.token) return;
      const count = Math.max(0, Math.floor(((now - start) / 1000) * speed));
      reveal(count);
      if (count < characters.length) requestAnimationFrame(tick);
    };
    tick(start);
  }
}
