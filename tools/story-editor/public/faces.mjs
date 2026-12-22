// The Faces panel, and how "Use here" writes a face into a line. The parser decides what the script means; this only
// rewrites the start of one spoken or narration line.

const HEADER = /^(scene\s|order\s+-?\d+$|note:|when\s)/;
const NOT_A_LINE = /^($|\/\/|\[|== |-> |(if|elif)\s.*:$|else:?$)/;
const SPEECH = /^(Her|Me)( \([A-Za-z0-9_]+\))?:(?= |$)/;
const RANDOM = /^(random(?: Her| Me)?)( \([A-Za-z0-9_]+\))?:$/;
const NARRATION = /^\([A-Za-z0-9_]+\) +(?=\S)/;
/** The line without its indentation, a typed `#id` and trailing spaces. */
const codeOf = (line) => line.trim().replace(/\s{2,}#\S+$/, "");
const indentOf = (line) => /^[ \t]*/.exec(line)[0];

/** The `random` line whose block holds line `at`, or -1. */
function randomAbove(lines, at) {
  for (let i = at - 1, depth = indentOf(lines[at]).length; i >= 0 && depth > 0; i -= 1) {
    if (!codeOf(lines[i]) || indentOf(lines[i]).length >= depth) continue;
    depth = indentOf(lines[i]).length;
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
  const block = randomAbove(lines, at);
  if (block >= 0) at = block;
  const indent = indentOf(lines[at]);
  const code = codeOf(lines[at]);
  // A leading backslash keeps everything after it as text, so there is nowhere to write a face.
  if (NOT_A_LINE.test(code) || HEADER.test(code) || code.startsWith("\\")) return null;

  const face = name === null ? "" : ` (${name})`;
  const random = RANDOM.exec(code);
  const speech = SPEECH.exec(code);
  let old;
  let text;
  if (random) [old, text] = [random[0], `${random[1]}${face}:`];
  else if (speech) [old, text] = [speech[0], `${speech[1]}${face}:`];
  else [old, text] = [NARRATION.exec(code)?.[0] ?? "", name === null ? "" : `(${name}) `];
  const start = lines.slice(0, at).reduce((sum, line) => sum + line.length + 1, 0) + indent.length;
  return { start, end: start + old.length, text, line: at + 1 };
}

/** `faceEdit`, refused unless the parser still reads the changed line as a node line. */
export async function checkedFaceEdit(source, cursor, name, nodeLinesOf) {
  const edit = faceEdit(source, cursor, name);
  const refusal = "Put the cursor on a spoken or narration line.";
  if (!edit) throw new Error(refusal);
  const result = source.slice(0, edit.start) + edit.text + source.slice(edit.end);
  if (!(await nodeLinesOf(result))?.includes(edit.line)) throw new Error(refusal);
  return edit;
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
