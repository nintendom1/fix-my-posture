// Syntax colouring for the editor's layer behind the textarea. Colour only: the Swift tool is the only parser.

const escapes = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" };
export const escapeHTML = (text) => String(text).replace(/[&<>"]/g, (c) => escapes[c]);

function inline(text, base) {
  return text.split(/(\{[a-z_]+\})/).filter(Boolean)
    .map((part) => ({ cls: /^\{[a-z_]+\}$/.test(part) ? "fill" : base, text: part }));
}

/** One line as `{cls, text}` pieces whose texts join back to the line. */
export function tokens(line, { inHeader = false } = {}) {
  const indent = line.slice(0, line.length - line.trimStart().length);
  const rest = line.slice(indent.length);
  const pieces = indent ? [{ cls: "", text: indent }] : [];
  const push = (cls, text) => { if (text) pieces.push({ cls, text }); };
  let match;
  if (rest.startsWith("//")) push("comment", rest);
  else if (inHeader && (match = /^(scene|order|note:|when)(\s.*|)$/.exec(rest))) {
    push("keyword", match[1]);
    push("header", match[2]);
  } else if (rest.startsWith("[")) push("direction", rest);
  else if ((match = /^(if|elif)(\s.*)(:)$/.exec(rest))) {
    push("keyword", match[1]);
    push("condition", match[2]);
    push("keyword", match[3]);
  } else if (rest === "else:") push("keyword", rest);
  else if (rest.startsWith("== ") || rest.startsWith("-> ")) push("jump", rest);
  else if ((match = /^(random\s+)?(Her|Me)(\s*\([^)]*\))?(:)(.*)$/.exec(rest))) {
    push("keyword", match[1]);
    push("speaker", match[2]);
    push("expression", match[3]);
    push("speaker", match[4]);
    pieces.push(...inline(match[5], "speech"));
  } else if ((match = /^(\([a-z0-9_]+\))(.*)$/.exec(rest))) {
    push("expression", match[1]);
    pieces.push(...inline(match[2], "narration"));
  } else pieces.push(...inline(rest, "narration"));
  return pieces;
}

/** Splits the pieces at `column` (1-based) and marks everything from there as a problem. */
export function underline(pieces, column, severity) {
  const length = pieces.reduce((sum, piece) => sum + piece.text.length, 0);
  const from = Math.max(0, Math.min(column - 1, length - 1));
  const result = [];
  let at = 0;
  for (const piece of pieces) {
    const cut = Math.max(0, Math.min(piece.text.length, from - at));
    if (cut > 0) result.push({ ...piece, text: piece.text.slice(0, cut) });
    if (cut < piece.text.length) result.push({ ...piece, text: piece.text.slice(cut), mark: severity });
    at += piece.text.length;
  }
  return result;
}

export function highlight(text, problems = []) {
  let inHeader = true;
  return text.split("\n").map((line, index) => {
    const trimmed = line.trim();
    let pieces = tokens(line, { inHeader });
    if (trimmed && !trimmed.startsWith("//") && !/^(scene|order|note:|when)(\s|$)/.test(trimmed)) inHeader = false;
    const here = problems.filter((problem) => problem.line === index + 1);
    const worst = here.find((problem) => problem.severity === "error") ?? here[0];
    if (worst) pieces = underline(pieces, worst.column, worst.severity);
    const html = pieces.map((piece) => {
      const classes = [piece.cls, piece.mark && `mark-${piece.mark}`].filter(Boolean).join(" ");
      return classes ? `<span class="${classes}">${escapeHTML(piece.text)}</span>` : escapeHTML(piece.text);
    }).join("");
    const lineClass = worst ? ` problem-${worst.severity}` : "";
    return `<div class="line${lineClass}">${html || "​"}</div>`;
  }).join("");
}
