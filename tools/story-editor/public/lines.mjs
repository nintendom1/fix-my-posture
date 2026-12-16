// Hidden node ids. The file keeps `  #id` at the end of every node line; the textarea shows the text without them.
// This module remembers which id belongs to which line through edits, so a saved visit can still resume by id.

const TAG = /[ \t]{2,}#([a-z0-9._-]*-[a-z0-9._-]*)[ \t]*$/;
const HEADER = /^(scene(?=\s)|order(?=\s+-?\d+$)|note:|when(?=\s))/;
const ALPHABET = "0123456789abcdefghijklmnopqrstuvwxyz";

/** For each line, whether it is a node line and so carries a `#id` when saved. */
export function nodeLines(texts) {
  let inHeader = true;
  const headers = new Set();
  let randomIndent = null;
  return texts.map((raw) => {
    const text = raw.replace(TAG, "");
    const trimmed = text.trim();
    if (trimmed === "" || trimmed.startsWith("//")) return false;
    const indent = text.length - text.trimStart().length;
    if (randomIndent !== null) {
      if (indent > randomIndent) return false;
      randomIndent = null;
    }
    if (inHeader) {
      // Each header statement comes once, so a narration line such as "when she looks up" after `when` is a node.
      const header = indent === 0 ? HEADER.exec(trimmed)?.[1] : undefined;
      if (header && !headers.has(header)) {
        headers.add(header);
        return false;
      }
      inHeader = false;
    }
    if (trimmed === "else:" || trimmed.startsWith("== ")) return false;
    if (/^random\s+[^:"]+:$/.test(trimmed)) randomIndent = indent;
    return true;
  });
}

/** Reads a scene file into `{text, id}` entries, with the tags taken off node lines. */
export function parseFile(source) {
  const raw = source.replace(/\r\n?/g, "\n").split("\n");
  const isNode = nodeLines(raw);
  return raw.map((line, index) => {
    const match = isNode[index] ? TAG.exec(line) : null;
    return match ? { text: line.slice(0, match.index), id: match[1] } : { text: line, id: null };
  });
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
  constructor(source = "", { sceneID = "scene", random = Math.random } = {}) {
    this.entries = parseFile(source);
    this.sceneID = sceneID;
    this.random = random;
    /** Text of a removed line to the ids it had, so cut-and-paste and undo give a line its id back. */
    this.removed = new Map();
    this.prefix = usualPrefix(this.entries.map((entry) => entry.id), sceneID);
  }

  get text() { return visibleText(this.entries); }

  /** Takes the textarea's new value and carries each id to the line it now belongs to. */
  update(value) {
    const next = value.replace(/\r\n?/g, "\n").split("\n");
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
      const i = old.findIndex((entry, index) => !oldUsed[index] && entry.id && entry.text === next[j]);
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
      list.push(entry.id);
      this.removed.set(entry.text, list);
    });
    const taken = new Set(ids.filter(Boolean));
    next.forEach((text, j) => {
      if (newUsed[j]) return;
      const list = this.removed.get(text);
      const id = list?.find((candidate) => !taken.has(candidate));
      if (!id) return;
      list.splice(list.indexOf(id), 1);
      ids[j] = id;
      taken.add(id);
    });
    this.entries = next.map((text, j) => ({ text, id: ids[j] }));
  }

  /** The file's content: every node line tagged, new lines given an id that stays with them. */
  compose() {
    const isNode = nodeLines(this.entries.map((entry) => entry.text));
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
