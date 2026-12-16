// The Music panel, and where "Use here" puts a `[music …]` direction. The parser decides what the script means; this
// only chooses a place for the new line.

const indentOf = (line) => /^[ \t]*/.exec(line)[0];
const HEADER = /^(scene\s|order\s+-?\d+$|note:|when\s)/;
const MUSIC = /\[\s*music +[^\]\s]+\s*\]/;

/**
 * The edit that makes `mood` play at the line holding `cursor`: a music direction there is replaced, otherwise one is
 * inserted above at the same indentation. `{start, end, text}` of the replacement, and `caret` after it.
 */
export function musicEdit(source, cursor, mood) {
  const lines = source.split("\n");
  const offset = (index) => lines.slice(0, index).reduce((sum, line) => sum + line.length + 1, 0);
  const direction = `[music ${mood}]`;
  let at = source.slice(0, cursor).split("\n").length - 1;

  // Above the header nothing is allowed, so a cursor up there means the first line of the body.
  let body = 0;
  while (body < lines.length && (/^\s*(\/\/.*)?$/.test(lines[body]) || HEADER.test(lines[body].trim()))) body += 1;
  at = Math.max(at, body);

  const found = MUSIC.exec(lines[at] ?? "");
  if (found && lines[at].slice(0, found.index).trim() === "") {
    const start = offset(at) + found.index;
    return { start, end: start + found[0].length, text: direction, caret: start + direction.length };
  }

  // A `random` block holds only texts, so the direction goes above the whole block.
  for (let i = at - 1, depth = indentOf(lines[at] ?? "").length; i >= 0 && depth > 0; i -= 1) {
    if (!lines[i].trim() || indentOf(lines[i]).length >= depth) continue;
    depth = indentOf(lines[i]).length;
    if (/^random\b.*:$/.test(lines[i].trim().replace(/\s{2,}#\S+$/, ""))) { at = i; break; }
  }

  // A blank line takes the next line's indentation; above `else`/`elif` the new line ends the block before them.
  let like = at;
  while (like < lines.length && !lines[like].trim()) like += 1;
  if (/^(else:?$|elif\s)/.test((lines[like] ?? "").trim())) {
    like -= 1;
    while (like > 0 && !lines[like].trim()) like -= 1;
  }
  const line = `${indentOf(lines[like] ?? "")}${direction}`;
  if (at >= lines.length) {
    const lead = source === "" || source.endsWith("\n") ? "" : "\n";
    return { start: source.length, end: source.length, text: `${lead}${line}`,
      caret: source.length + lead.length + line.length };
  }
  const start = offset(at);
  return { start, end: start, text: `${line}\n`, caret: start + line.length };
}

/** A name for a track's new mood: the track's key, numbered when taken. */
export function suggestMoodName(key, moods) {
  const base = key.toLowerCase().replace(/[^a-z0-9._-]+/g, "-").replace(/^-+|-+$/g, "") || "mood";
  let name = base;
  for (let n = 2; name in moods || name === "silence" || name === "keep"; n += 1) name = `${base}-${n}`;
  return name;
}

export const length = (seconds) => (Number.isFinite(seconds)
  ? `${Math.floor(seconds / 60)}:${String(Math.round(seconds) % 60).padStart(2, "0")}` : "?");

const make = (tag, properties = {}, ...children) => {
  const node = Object.assign(document.createElement(tag), properties);
  node.append(...children);
  return node;
};

/**
 * Draws the panel from `GET /api/music`. `actions`: `use(mood)`, `assign(mood, file)`, `audition(item)`;
 * `playing` is the file being auditioned.
 */
export function drawMusic(container, music, playing, actions) {
  const button = (label, action) => make("button", { type: "button", textContent: label, onclick: action });
  const play = (item) => button(playing === item.file ? "Stop" : "Play", () => actions.audition(item));
  const trackOf = (file) => music.tracks.find((track) => track.file === file);
  const moodNames = Object.keys(music.moods).sort();

  const moods = moodNames.map((mood) => {
    const track = trackOf(music.moods[mood]);
    const row = make("div", { className: "entry" }, make("strong", { textContent: mood }));
    if (mood === "silence") row.append(make("p", { textContent: "No music." }));
    else {
      const select = make("select", { ariaLabel: `Track for ${mood}` },
        ...music.tracks.map((item) => new Option(item.key, item.file)));
      select.value = music.moods[mood] ?? "";
      select.onchange = () => {
        const wanted = select.value;
        select.value = music.moods[mood] ?? "";
        actions.assign(mood, wanted);
      };
      row.append(make("p", { textContent: music.moods[mood] ?? "No track." }), select);
    }
    if (track) row.append(play(track));
    row.append(button("Use here", () => actions.use(mood)));
    return row;
  });
  const keep = make("div", { className: "entry" }, make("strong", { textContent: "keep" }),
    make("p", { textContent: "Names no mood: whatever is playing carries on." }),
    button("Use here", () => actions.use("keep")));

  const tracks = music.tracks.map((track) => {
    const uses = moodNames.filter((mood) => music.moods[mood] === track.file);
    const row = make("div", { className: "entry" }, make("strong", { textContent: track.key }),
      make("p", { textContent:
        `${track.file} · ${length(track.seconds)} · ${track.loops ? "loops" : "plays once"}` }),
      play(track));
    for (const mood of uses) row.append(button(`Use here (${mood})`, () => actions.use(mood)));
    if (!uses.length) row.append(button("Use here…", () => actions.addMood(track)));
    return row;
  });

  const unused = music.unused.map((item) => {
    const details = make("p", { textContent: `${item.file} · reading length…` });
    const probe = new Audio();
    probe.preload = "metadata";
    probe.onloadedmetadata = () => { details.textContent = `${item.file} · ${length(probe.duration)}`; };
    probe.src = item.url;
    return make("div", { className: "entry" }, details,
      make("p", { textContent: "Audition only: its volume has not been measured, so no mood can play it." }),
      play(item));
  });

  const section = (title, rows) => make("section", {}, make("h3", { textContent: title }), ...rows);
  container.replaceChildren(section("Moods", [...moods, keep]), section("Tracks", tracks),
    ...(unused.length ? [section("Unused files", unused)] : []));
}
