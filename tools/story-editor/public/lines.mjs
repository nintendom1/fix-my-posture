// Hidden node ids. The file keeps `  #id` at the end of every node line; the textarea shows the text without them.
// This module remembers which id belongs to which line through edits, so a saved visit can still resume by id.

// Which lines are node lines is the parser's decision (`nodeLines` from `narrative-tool parse`), never guessed here.

// The parser's tag: `#id` with a hyphen, straight after two spaces or a tab.
const TAG = /[ \t]*(?:  |\t)#([a-z0-9._-]*-[a-z0-9._-]*)[ \t]*$/;
const ALPHABET = "0123456789abcdefghijklmnopqrstuvwxyz";

/**
 * Reads a scene file into `{text, id}` entries, with the tags taken off the 1-based `nodeLines`. `null` (the parser
 * could not be asked) takes them off every line but comments.
 */
export function parseFile(source, nodeLines = []) {
  const isNode = new Set(nodeLines ?? []);
  return source.replace(/\r\n?/g, "\n").split("\n").map((line, index) => {
    const node = nodeLines ? isNode.has(index + 1) : !line.trimStart().startsWith("//");
    const match = node ? TAG.exec(line) : null;
    return match ? { text: line.slice(0, match.index), id: match[1] } : { text: line, id: null };
  });
}

// MARK: Whole lines (Cmd-C, Cmd-X and Cmd-V with nothing selected)

/** The line holding offset `at`: its 0-based `index`, `start`, `end` (before the newline), `column` and `text`. */
export function lineAt(value, at) {
  const start = at > 0 ? value.lastIndexOf("\n", at - 1) + 1 : 0;
  const found = value.indexOf("\n", at);
  const end = found < 0 ? value.length : found;
  return { index: value.slice(0, start).split("\n").length - 1, start, end, column: at - start,
    text: value.slice(start, end) };
}

/** What to delete to cut the cursor's line, and where the cursor goes: the same column of the line that moves up. */
export function cutEdit(value, at) {
  const line = lineAt(value, at);
  if (line.end < value.length) {
    const next = lineAt(value, line.end + 1);
    return { start: line.start, end: line.end + 1, caret: line.start + Math.min(line.column, next.text.length) };
  }
  if (line.start === 0) return { start: 0, end: line.end, caret: 0 };
  // The last line: nothing moves up, so the cursor goes to the line above.
  const previous = lineAt(value, line.start - 1);
  return { start: line.start - 1, end: line.end,
    caret: previous.start + Math.min(line.column, previous.text.length) };
}

/** Where a copied or cut line `clip` (with its newline) goes: above the cursor's line, the cursor staying put. */
export function pasteEdit(value, at, clip) {
  const { start } = lineAt(value, at);
  return { start, end: start, text: clip, caret: at + clip.length };
}

export function visibleText(entries) {
  return entries.map((entry) => entry.text).join("\n");
}

function bigrams(text) {
  const set = new Set();
  for (let i = 0; i < text.length - 1; i += 1) set.add(text.slice(i, i + 2));
  return set;
}

function similarity(a, b) {
  const x = bigrams(a.trim());
  const y = bigrams(b.trim());
  if (x.size === 0 || y.size === 0) return 0;
  let shared = 0;
  for (const gram of x) if (y.has(gram)) shared += 1;
  // How alike the two are, and how much of the old line `a` survives in `b`: a line that was only extended is
  // still that line, even when a shorter new neighbour looks more alike.
  return ((2 * shared) / (x.size + y.size) + shared / x.size) / 2;
}

/** Best order-preserving pairing of `n` items with `m` items; `score` returns 0 for a pair that may not be made. */
function align(n, m, score) {
  const best = Array.from({ length: n + 1 }, () => new Array(m + 1).fill(0));
  for (let i = n - 1; i >= 0; i -= 1) {
    for (let j = m - 1; j >= 0; j -= 1) {
      const value = score(i, j);
      best[i][j] = Math.max(best[i + 1][j], best[i][j + 1], value > 0 ? value + best[i + 1][j + 1] : 0);
    }
  }
  const pairs = [];
  let i = 0;
  let j = 0;
  while (i < n && j < m) {
    const value = score(i, j);
    if (value > 0 && best[i][j] === value + best[i + 1][j + 1]) { pairs.push([i, j]); i += 1; j += 1; }
    else if (best[i][j] === best[i + 1][j]) i += 1;
    else j += 1;
  }
  return pairs;
}

export class SceneDocument {
  constructor(source = "", { sceneID = "scene", random = Math.random, nodeLines = [] } = {}) {
    this.entries = parseFile(source, nodeLines);
    this.sceneID = sceneID;
    this.random = random;
    /** Text of a removed line to the ids it had, so cut-and-paste and undo give a line its id back. */
    this.removed = new Map();
    /** The documents either side of each line cut or paste, so undo and redo restore exactly those ids. */
    this.steps = [];
    this.prefix = usualPrefix(this.entries.map((entry) => entry.id), sceneID);
  }

  get text() { return visibleText(this.entries); }

  /** Keeps the ids of the document this one replaces, so bringing its text back brings its ids back too. */
  inherit(previous) {
    const lost = [...previous.removed].flatMap(([text, list]) => list.map((item) => [text, item]));
    previous.entries.forEach(({ text, id }, index) => { if (id) lost.push([text, { id, index }]); });
    for (const [text, item] of lost) this.removed.set(text, [...(this.removed.get(text) ?? []), { ...item }]);
  }

  /** Line `index` as the line clipboard holds it. The id stays here, never on the system clipboard. */
  copyLine(index) {
    const { text, id } = this.entries[index];
    return { text, id, sceneID: this.sceneID, cut: false };
  }

  /** Removes exactly line `index`, which a comparison of texts cannot tell from an identical neighbour. */
  cutLine(index) {
    const line = { ...this.copyLine(index), cut: true };
    const only = this.entries.length === 1;
    this.step(this.entries.toSpliced(index, 1, ...(only ? [{ text: "", id: null }] : [])));
    if (line.id) this.removed.set(line.text, [...(this.removed.get(line.text) ?? []), { id: line.id, index }]);
    return line;
  }

  /** Inserts `line` above line `index`. A cut line brings its id while no line here has it; a copy gets a new one. */
  pasteLine(index, line) {
    const moved = line.cut && line.sceneID === this.sceneID && !this.entries.some((entry) => entry.id === line.id);
    this.step(this.entries.toSpliced(index, 0, { text: line.text, id: moved ? line.id : null }));
  }

  step(entries) {
    this.steps.push([this.entries, entries].map((list) => ({ text: visibleText(list), entries: list })));
    this.entries = entries;
  }

  /** Takes the textarea's new value and carries each id to the line it now belongs to. */
  update(value) {
    const shown = value.replace(/\r\n?/g, "\n");
    const current = this.text;
    if (shown === current) return;
    for (const [before, after] of this.steps.toReversed()) {
      const back = current === after.text && shown === before.text;
      if (back || (current === before.text && shown === after.text)) {
        this.entries = (back ? before : after).entries;
        return;
      }
    }
    const next = shown.split("\n");
    const old = this.entries;
    const ids = new Array(next.length).fill(null);
    const oldUsed = new Array(old.length).fill(false);
    const newUsed = new Array(next.length).fill(false);
    const match = (i, j) => { oldUsed[i] = true; newUsed[j] = true; ids[j] = old[i].id; };

    let start = 0;
    while (start < old.length && start < next.length && old[start].text === next[start]) { match(start, start); start += 1; }
    let endOld = old.length;
    let endNew = next.length;
    while (endOld > start && endNew > start && old[endOld - 1].text === next[endNew - 1]) {
      endOld -= 1; endNew -= 1; match(endOld, endNew);
    }
    // Unchanged lines inside the edited span.
    const anchors = align(endOld - start, endNew - start, (i, j) =>
      old[start + i].text === next[start + j] ? (next[start + j].trim() ? 1 : 0.1) : 0);
    for (const [i, j] of anchors) match(start + i, start + j);
    // Lines moved within this edit.
    for (let j = start; j < endNew; j += 1) {
      if (newUsed[j] || !next[j].trim()) continue;
      // Among identical lines the nearest one, so `[end]` and other repeats keep their own ids.
      let i = -1;
      old.forEach((entry, index) => {
        if (oldUsed[index] || !entry.id || entry.text !== next[j]) return;
        if (i < 0 || Math.abs(index - j) < Math.abs(i - j)) i = index;
      });
      if (i >= 0) match(i, j);
    }
    // Lines edited in place: pair what is left between two matched lines.
    let fromOld = start;
    let fromNew = start;
    for (const [i, j] of [...anchors.map(([a, b]) => [start + a, start + b]), [endOld, endNew]]) {
      const left = range(fromOld, i).filter((index) => !oldUsed[index] && old[index].id);
      const right = range(fromNew, j).filter((index) => !newUsed[index]);
      for (const [a, b] of align(left.length, right.length, (a, b) =>
        (next[right[b]].trim() ? 0.1 : 0.01) + similarity(old[left[a]].text, next[right[b]]))) {
        match(left[a], right[b]);
      }
      fromOld = i + 1;
      fromNew = j + 1;
    }

    old.forEach((entry, index) => {
      if (oldUsed[index] || !entry.id) return;
      const list = this.removed.get(entry.text) ?? [];
      list.push({ id: entry.id, index });
      this.removed.set(entry.text, list);
    });
    const taken = new Set(ids.filter(Boolean));
    next.forEach((text, j) => {
      if (newUsed[j]) return;
      const list = this.removed.get(text);
      const [found] = (list ?? []).filter((candidate) => !taken.has(candidate.id))
        .sort((a, b) => Math.abs(a.index - j) - Math.abs(b.index - j));
      if (!found) return;
      list.splice(list.indexOf(found), 1);
      ids[j] = found.id;
      taken.add(found.id);
    });
    this.entries = next.map((text, j) => ({ text, id: ids[j] }));
  }

  /**
   * The file's content: every node line tagged, new lines given an id that stays with them. `nodeLines` is the
   * parser's answer for `text`; without one (the tool failed) only lines that already have an id are tagged.
   */
  compose(nodeLines) {
    const lines = nodeLines && new Set(nodeLines);
    const isNode = this.entries.map((entry, index) =>
      lines ? lines.has(index + 1) : Boolean(entry.id || TAG.test(entry.text)));
    const typed = this.entries.map((entry, index) => (isNode[index] ? TAG.exec(entry.text)?.[1] ?? null : null));
    const reserved = new Set(typed.filter(Boolean));
    const seen = new Set();
    return this.entries.map((entry, index) => {
      if (!isNode[index]) return entry.text;
      // A tag typed or pasted into the textarea wins, unless another line already has it.
      const text = entry.text.replace(TAG, "").trimEnd();
      let id = typed[index] ?? entry.id;
      if (!id || seen.has(id) || (!typed[index] && reserved.has(id))) {
        const used = new Set([...seen, ...reserved, ...this.entries.map((other) => other.id)]);
        id = makeID(this.prefix, used, this.random);
      }
      seen.add(id);
      entry.id = id;
      return `${text}  #${id}`;
    }).join("\n");
  }
}

function range(from, to) {
  return Array.from({ length: Math.max(0, to - from) }, (_, index) => from + index);
}

export function usualPrefix(ids, sceneID) {
  const counts = new Map();
  for (const id of ids) {
    if (!id || id.startsWith("auto-")) continue;
    const prefix = id.slice(0, id.lastIndexOf("-"));
    if (prefix) counts.set(prefix, (counts.get(prefix) ?? 0) + 1);
  }
  const best = [...counts].sort((a, b) => b[1] - a[1])[0];
  if (best) return best[0];
  const words = sceneID.split(/[^a-z0-9]+/).filter(Boolean);
  if (words.length > 1) return words.map((word) => word[0]).join("");
  return words[0]?.slice(0, 2) ?? "sc";
}

export function makeID(prefix, used, random = Math.random) {
  for (;;) {
    let suffix = "";
    for (let i = 0; i < 5; i += 1) suffix += ALPHABET[Math.floor(random() * ALPHABET.length)];
    const id = `${prefix}-${suffix}`;
    if (!used.has(id)) return id;
  }
}
