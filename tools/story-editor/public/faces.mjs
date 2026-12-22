// The Faces panel, and how "Use here" writes a face into a line. The parser decides what the script means; this only
// rewrites the start of one spoken or narration line.

const HEADER = /^(scene\s|order\s+-?\d+$|note:|when\s)/;
const NOT_A_LINE = /^($|\/\/|\[|== |-> |(if|elif)\s.*:$|else:?$)/;
/** Empty lines and comments, which the parser skips wherever they stand. */
const NO_STATEMENT = /^($|\/\/)/;
const SPEECH = /^(Her|Me)( \([A-Za-z0-9_]+\))?:(?= |$)/;
const RANDOM = /^(random(?: +(?:Her|Me)(?=[ :]))?)(?: +\([^()]+\))? *:$/;
const NARRATION = /^\([A-Za-z0-9_]+\) \s*(?=\S)/;
/** The line without its indentation, a typed `#id` and trailing spaces. */
const codeOf = (line) => line.trim().replace(/\s{2,}#\S+$/, "");
const indentOf = (line) => /^[ \t]*/.exec(line)[0];
/** How deep a line stands, counted as the parser counts: a tab is two columns. */
const depthOf = (line) => indentOf(line).replaceAll("\t", "  ").length;

/** The `random` line whose block holds line `at`, or -1. */
function randomAbove(lines, at) {
  for (let i = at - 1, depth = depthOf(lines[at]); i >= 0 && depth > 0; i -= 1) {
    if (NO_STATEMENT.test(codeOf(lines[i])) || depthOf(lines[i]) >= depth) continue;
    depth = depthOf(lines[i]);
    if (RANDOM.test(codeOf(lines[i]))) return i;
  }
  return -1;
}

/**
 * The edit that gives the line holding `cursor` the face `name`, or takes its face off when `name` is null. Only the
 * start of the line changes, so the line keeps its id. A text inside a `random` block gets it on the `random` line.
 * `{start, end, text, line}`; `null` when the line cannot take a face.
 */
export function faceEdit(source, cursor, name) {
  const lines = source.split("\n");
  let at = source.slice(0, cursor).split("\n").length - 1;
  // Not a text, wherever it stands: a comment among a random block's texts must not change the block.
  if (NO_STATEMENT.test(codeOf(lines[at]))) return null;
  const block = randomAbove(lines, at);
  if (block >= 0) at = block;
  const indent = indentOf(lines[at]);
  const code = codeOf(lines[at]);
  if (NOT_A_LINE.test(code) || HEADER.test(code)) return null;

  const face = name === null ? "" : ` (${name})`;
  const random = RANDOM.exec(code);
  const speech = SPEECH.exec(code);
  let old;
  let text;
  if (random) [old, text] = [random[0], `${random[1]}${face}:`];
  else if (speech) [old, text] = [speech[0], `${speech[1]}${face}:`];
  // After a face everything is text, as it is after the backslash the face replaces.
  else if (code.startsWith("\\")) [old, text] = name === null ? ["", ""] : ["\\", `(${name}) `];
  else [old, text] = [NARRATION.exec(code)?.[0] ?? "", name === null ? "" : `(${name}) `];
  const start = lines.slice(0, at).reduce((sum, line) => sum + line.length + 1, 0) + indent.length;
  return { start, end: start + old.length, text, line: at + 1 };
}

const without = (node) => JSON.stringify({ ...node, expression: undefined });

/** The one node whose face differs, `null` when nothing differs, `undefined` when anything else changed. */
function onlyFaceChanged(before, after) {
  if (before.nodes.length !== after.nodes.length) return undefined;
  const changed = after.nodes.filter((node, i) => JSON.stringify(node) !== JSON.stringify(before.nodes[i]));
  if (changed.length === 0) return null;
  const at = after.nodes.indexOf(changed[0]);
  return changed.length === 1 && without(changed[0]) === without(before.nodes[at]) ? changed[0] : undefined;
}

/**
 * `faceEdit`, refused unless the parser reads the same scene with only that line's face changed. `sceneOf(text)` is the
 * parsed scene, or null. A face on the player's line is refused too: the app plays no story with one.
 */
export async function checkedFaceEdit(source, cursor, name, sceneOf) {
  const edit = faceEdit(source, cursor, name);
  if (!edit) throw new Error("Put the cursor on a spoken or narration line.");
  if (edit.text === source.slice(edit.start, edit.end)) return edit;
  const before = await sceneOf(source);
  if (!before) throw new Error("Fix the scene's first line before setting a face.");
  // Without its face, narration such as `(sad) [end]` would be read as a direction; a backslash keeps it as text.
  for (const text of name === null && edit.text === "" ? ["", "\\"] : [edit.text]) {
    const after = await sceneOf(source.slice(0, edit.start) + text + source.slice(edit.end));
    const node = after && onlyFaceChanged(before, after);
    // The line already has this face, only written with other spacing, which stays.
    if (node === null) return { ...edit, text: source.slice(edit.start, edit.end) };
    if (!node || (node.expression ?? null) !== name) continue;
    if (node.speaker === "me" && name !== null) {
      throw new Error(`The player has no face. To change hers here, put [her ${name}] on a line above.`);
    }
    return { ...edit, text };
  }
  throw new Error("The face was not set: it would change more than this line's face.");
}

/** Draws each face as the sprite cropped around `anchor`. `use(name)` is called with null for "no face". */
export function drawFaces(container, sprite, anchor, use) {
  const make = (tag, props, ...children) => {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
  };
  // The sprite is drawn 210% as wide as the square thumbnail, with the face in the middle.
  const zoom = 2.1;
  const layer = (src) => {
    const image = make("img", { src, alt: "" });
    image.addEventListener("load", () => {
      image.style.width = `${zoom * 100}%`;
      image.style.left = `${(0.5 - anchor.x * zoom) * 100}%`;
      image.style.top = `${(0.5 - anchor.y * zoom * (image.naturalHeight / image.naturalWidth)) * 100}%`;
    });
    return image;
  };
  const card = ([name, url]) => {
    const button = make("button", { type: "button", className: "faceCard", title: `Use (${name}) here` },
      make("span", { className: "faceThumb" }, layer(sprite.base), layer(url)), make("span", {}, name));
    button.dataset.face = name;
    button.addEventListener("click", () => use(name));
    return button;
  };
  const none = make("button", { type: "button", textContent: "No face here (keep the one before)" });
  none.addEventListener("click", () => use(null));
  container.replaceChildren(make("div", { className: "faceGrid" }, ...Object.entries(sprite.faces).map(card)), none);
}
