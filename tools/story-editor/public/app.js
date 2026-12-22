import { checkedFaceEdit, drawFaces } from "./faces.mjs";
import { highlight } from "./highlight.mjs";
import { cutEdit, lineAt, pasteEdit, SceneDocument } from "./lines.mjs";
import { checkedMusicEdit, drawMusic, suggestMoodName } from "./music.mjs";
import { Preview } from "./preview.mjs";
import { Sound } from "./audio.mjs";

const $ = (selector) => document.querySelector(selector);
const source = $("#source");
const picker = $("#scene");
const NEW_SCENE = "+new";

const stored = JSON.parse(localStorage.getItem("story-editor") ?? "{}");
const settings = { renderMode: "live", playMode: "play", muted: false, scene: null, ...stored };
const keep = () => localStorage.setItem("story-editor", JSON.stringify(settings));

let scenes = [];
let current = null;
let scene = new SceneDocument();
let savedText = "";
/** The hash of the file as last read or written; `null` once it is known to be gone. */
let version = null;
/** The open scene's file was deleted on disk, so nothing there holds this text. */
let gone = false;
let problems = [];
let assets = null;
let preview = null;
let sound = null;
let renderRun = 0;
let parseRun = 0;
let parseTimer;
let renderTimer;
let shownLine = null;
let music = null;
let auditioning = null;
let shownFace = null;

async function api(path, method = "GET", body) {
  const response = await fetch(path, {
    method,
    headers: method === "GET" ? {} : { "Content-Type": "application/json", "X-Story-Editor": "1" },
    body: body && JSON.stringify(body),
  });
  const value = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw Object.assign(new Error(value.error ?? `HTTP ${response.status}`), { status: response.status, value });
  }
  return value;
}

function status(message, isError = false) {
  $("#status").textContent = message;
  $("#status").classList.toggle("error", isError);
}

const report = (error) => status(error.message, true);
const dirty = () => current !== null && (gone || source.value !== savedText);
const cursorLine = () => source.value.slice(0, source.selectionStart).split("\n").length;

// MARK: Editor

function paint() {
  $("#highlight").innerHTML = highlight(source.value, problems);
  $("#save").textContent = dirty() ? "Save •" : "Save";
}

function showProblems(list) {
  problems = [...list].sort((a, b) => a.line - b.line || a.column - b.column);
  const items = problems.map((problem) => {
    const item = document.createElement("li");
    const button = document.createElement("button");
    button.className = problem.severity;
    button.textContent = `Line ${problem.line}: ${problem.message}`;
    button.addEventListener("click", () => goTo(problem.line, problem.column));
    item.append(button);
    return item;
  });
  $("#problems").replaceChildren(...items);
  paint();
}

function goTo(line, column) {
  const lines = source.value.split("\n");
  const start = lines.slice(0, line - 1).reduce((sum, text) => sum + text.length + 1, 0);
  const at = start + Math.min(Math.max(column - 1, 0), lines[line - 1]?.length ?? 0);
  source.focus({ preventScroll: true });
  source.setSelectionRange(at, at);
  $("#highlight").children[line - 1]?.scrollIntoView({ block: "center" });
  cursorMoved();
}

/**
 * The textarea's text with every node line tagged, as the parser sees the lines. Null when another scene was opened
 * meanwhile.
 */
async function tagged() {
  const id = current;
  for (;;) {
    const shown = source.value;
    // A tool that fails must not stop a save, so the ids already known are kept.
    const nodeLines = await api("/api/parse", "POST", { text: shown }).then((result) => result.nodeLines, () => null);
    if (id !== current) return null;
    if (source.value === shown) return { shown, text: scene.compose(nodeLines) };
  }
}

async function check() {
  const run = ++parseRun;
  try {
    const composed = await tagged();
    if (!composed || run !== parseRun) return;
    const result = await api("/api/parse", "POST", { text: composed.text });
    if (run === parseRun) showProblems(result.problems ?? []);
  } catch (error) { report(error); }
}

function edited() {
  scene.update(source.value);
  paint();
  clearTimeout(parseTimer);
  parseTimer = setTimeout(check, 300);
  if (settings.renderMode === "live") {
    clearTimeout(renderTimer);
    renderTimer = setTimeout(() => render({ play: cursorLine() !== shownLine && settings.playMode === "play" }), 400);
  }
}

function cursorMoved() {
  if (settings.renderMode !== "live" || cursorLine() === shownLine) return;
  clearTimeout(renderTimer);
  renderTimer = setTimeout(() => render(), 150);
}

/** Inserts through the browser's own editing, so Cmd-Z takes it back. */
function insert(snippet, ownLine) {
  source.focus({ preventScroll: true });
  let text = snippet;
  if (ownLine) {
    const end = source.value.indexOf("\n", source.selectionStart);
    const at = end < 0 ? source.value.length : end;
    const lineStart = source.value.lastIndexOf("\n", source.selectionStart - 1) + 1;
    const blank = source.value.slice(lineStart, at).trim() === "";
    source.setSelectionRange(blank ? lineStart : at, at);
    if (!blank) text = `\n${snippet}`;
  }
  if (!document.execCommand("insertText", false, text)) {
    source.setRangeText(text, source.selectionStart, source.selectionEnd, "end");
    edited();
  }
}

// MARK: Line clipboard

/** The last line copied or cut with nothing selected. Pasted as a line only while the clipboard still holds it. */
let lineClip = null;
/** The text the next `copy` event must write, while a shortcut is copying a line. */
let copying = null;
const isMac = /Mac|iP(ad|hone)/.test(navigator.platform);
const nothingSelected = () => source.selectionStart === source.selectionEnd;
const clipText = () => `${lineClip.text}\n`;

/** Replaces a range through the browser's editing, as one Cmd-Z step, then puts the cursor at `caret`. */
function replace({ start, end, text = "", caret }) {
  source.focus({ preventScroll: true });
  source.setSelectionRange(start, end);
  const done = start === end && !text
    || (text ? document.execCommand("insertText", false, text) : document.execCommand("delete"));
  if (!done) {
    source.setRangeText(text, start, end);
    edited();
  }
  source.setSelectionRange(caret, caret);
  cursorMoved();
}

/** Holds the cursor's line, and takes it out of the script when `cut`. */
function takeLine(cut) {
  const at = source.selectionStart;
  const { index } = lineAt(source.value, at);
  if (!cut) {
    lineClip = scene.copyLine(index);
    return;
  }
  const edit = cutEdit(source.value, at);
  lineClip = scene.cutLine(index);
  replace(edit);
}

/** Cmd-C or Cmd-X with nothing selected. Safari sends no `copy` event then, so the line is selected for it. */
function copyWholeLine(cut) {
  const shown = source.value;
  const at = source.selectionStart;
  const line = lineAt(shown, at);
  copying = `${line.text}\n`;
  source.setSelectionRange(line.start, Math.min(line.end + 1, shown.length));
  document.execCommand("copy");
  source.setSelectionRange(at, at);
  const refused = copying;
  copying = null;
  if (refused === null) return takeLine(cut);
  const id = current;
  navigator.clipboard.writeText(refused).then(() => {
    if (id === current && source.value === shown && source.selectionStart === at) takeLine(cut);
  }, report);
}

/** Returns whether `text` was the held line, and so has been pasted as a new line. */
function pasteWholeLine(text) {
  if (!lineClip || !nothingSelected() || text.replace(/\r\n?/g, "\n") !== clipText()) return false;
  const at = source.selectionStart;
  const edit = pasteEdit(source.value, at, clipText());
  scene.pasteLine(lineAt(source.value, at).index, lineClip);
  replace(edit);
  return true;
}

/** Ctrl-V on a Mac pages down and sends no `paste` event, so the clipboard is read instead. */
async function pasteByControl() {
  const id = current;
  try {
    const text = await navigator.clipboard.readText();
    if (id !== current || !text || pasteWholeLine(text)) return;
    if (!document.execCommand("insertText", false, text)) {
      source.setRangeText(text, source.selectionStart, source.selectionEnd, "end");
      edited();
    }
  } catch { report(new Error("The browser did not let the editor read the clipboard. Paste with Cmd-V.")); }
}

for (const type of ["copy", "cut"]) {
  source.addEventListener(type, (event) => {
    if (copying !== null) {
      event.clipboardData.setData("text/plain", copying);
      copying = null;
    } else if (nothingSelected()) {
      // From the Edit menu, in browsers that send the event with nothing selected.
      event.clipboardData.setData("text/plain", `${lineAt(source.value, source.selectionStart).text}\n`);
      takeLine(type === "cut");
    } else {
      lineClip = null;
      return;
    }
    event.preventDefault();
  });
}
source.addEventListener("paste", (event) => {
  if (pasteWholeLine(event.clipboardData.getData("text/plain"))) event.preventDefault();
});
source.addEventListener("keydown", (event) => {
  if (!(event.metaKey || event.ctrlKey) || event.shiftKey || event.altKey) return;
  const key = event.key.toLowerCase();
  // On a Mac, Control does none of the three by itself.
  const control = isMac && !event.metaKey;
  if (key === "c" || key === "x") {
    if (nothingSelected()) copyWholeLine(key === "x");
    else if (control) document.execCommand(key === "x" ? "cut" : "copy");
    else return;
  } else if (key === "v" && control) pasteByControl();
  else return;
  event.preventDefault();
});

// MARK: Preview

function facts() {
  return Object.fromEntries([...document.querySelectorAll("[data-fact]")].map((input) =>
    [input.dataset.fact, input.type === "checkbox" ? Number(input.checked) : Number(input.value) || 0]));
}

/** Which of a `random` block's texts is on line `line`, or null when the cursor is not on one. */
function choiceAt(lines, box, line) {
  if (line <= box.line || line > box.endLine) return null;
  const texts = lines.slice(box.line, line).map((text) => text.trim()).filter((t) => t && !t.startsWith("//"));
  const index = texts.length - 1;
  return index >= 0 && index < box.choices.length ? index : null;
}

async function render({ play = settings.playMode === "play" } = {}) {
  if (!preview || current === null) return;
  const run = ++renderRun;
  const line = cursorLine();
  const lines = source.value.split("\n");
  try {
    const composed = await tagged();
    if (!composed || run !== renderRun) return;
    const request = { text: composed.text, facts: facts(), picks: {}, line };
    let result = await api("/api/play", "POST", request);
    const indexIn = (value) => {
      if (value.target != null) return value.target;
      const after = value.boxes.findIndex((box) => box.endLine >= line);
      return after < 0 ? value.boxes.length - 1 : after;
    };
    let box = result.boxes[indexIn(result)];
    if (box?.kind === "random") {
      const choice = choiceAt(lines, box, line);
      if (choice !== null && choice !== box.choice) {
        result = await api("/api/play", "POST", { ...request, picks: { [box.nodeID]: choice } });
        box = result.boxes[indexIn(result)];
      }
    }
    if (run !== renderRun) return;
    const forced = Object.entries(result.forced ?? {});
    $("#forced").hidden = !forced.length;
    $("#forced").textContent = `To reach this line, play assumed ${forced.map(([k, v]) => `${k} = ${v}`).join(", ")}.`;
    if (!box) {
      $("#boxInfo").textContent = "Nothing to show yet.";
      return;
    }
    shownLine = line;
    $("#boxInfo").textContent = `Line ${box.line} · ${box.kind} · ${box.mood ?? "no music"}`;
    shownFace = box.expression ?? box.stage.sprite.expression;
    markFace();
    sound.music(assets.moods[box.mood] ?? null, assets.moodGains[box.mood]);
    const track = music?.tracks.find((item) => item.file === music.moods[box.mood]);
    $("#musicHere").textContent = `At the cursor: ${box.mood ?? "no music"}${track ? ` (${track.key})` : ""}`;
    for (const cue of box.sounds ?? []) sound.cue(assets.cues[cue]);
    preview.show(result.boxes, indexIn(result), { play });
  } catch (error) { report(error); }
}

function fitPhone() {
  const phone = $("#phone");
  const scale = Math.min(1, 340 / phone.offsetWidth, (innerHeight - 170) / phone.offsetHeight);
  const clamped = Math.max(0.45, scale);
  phone.style.transform = `scale(${clamped})`;
  $("#phoneFit").style.width = `${phone.offsetWidth * clamped}px`;
  $("#phoneFit").style.height = `${phone.offsetHeight * clamped}px`;
}

// MARK: Scenes

function listScenes() {
  const options = scenes.map((item) =>
    new Option(`${item.title} (${item.id})${item.played ? "" : " · not played yet"}`, item.id));
  // A scene deleted outside the editor stays in the list while its text is still here.
  if (current !== null && !scenes.some((item) => item.id === current)) {
    options.push(new Option(`${current} (deleted on disk)`, current));
  }
  picker.replaceChildren(...options, new Option("New scene…", NEW_SCENE));
  picker.value = current ?? "";
  $("#unplayed").hidden = scenes.find((item) => item.id === current)?.played !== false;
}

const sceneURL = (id) => `/api/scenes/${encodeURIComponent(id)}`;

/** Takes a `GET` of the scene as the new document and returns the text to show. */
function adopt(id, file) {
  scene = new SceneDocument(file.text, { sceneID: id, nodeLines: file.nodeLines });
  savedText = scene.text;
  version = file.version;
  shownLine = null;
  showConflict(null);
  return scene.text;
}

async function open(id) {
  const file = await api(sceneURL(id));
  current = id;
  settings.scene = id;
  keep();
  source.value = adopt(id, file);
  source.setSelectionRange(0, 0);
  $("#editorScroll").scrollTop = 0;
  status("");
  listScenes();
  showProblems([]);
  await check();
  if (settings.renderMode === "live") await render();
}

const mayLeave = () => !dirty() || confirm("This scene has unsaved changes. Leave them behind?");

// MARK: Changes on disk

/** Shows the choice for a file that no longer matches what was opened, with its version now (`null` when gone). */
function showConflict(found) {
  const box = $("#conflict");
  box.hidden = !found;
  gone = found !== null && found.version === null;
  if (!found) return paint();
  const deleted = found.version === null;
  $("#conflictText").textContent = deleted
    ? `${current}.scene was deleted on disk. Your text is still here.`
    : `${current}.scene changed on disk. Your text is still here.`;
  $("#reload").hidden = deleted;
  $("#overwrite").dataset.version = JSON.stringify(found.version);
  paint();
}

async function checkDisk() {
  const id = current;
  if (id === null) return;
  const known = version;
  let found;
  try { found = (await api(sceneURL(id))).version; } catch (error) {
    if (error.status !== 404) return report(error);
    found = null;
  }
  if (id !== current || known !== version) return;
  showConflict(found === version ? null : { version: found });
}

/** Replaces the text with the file's, through the browser's editing so Cmd-Z brings the typed text back. */
async function reload() {
  const id = current;
  try {
    const file = await api(sceneURL(id));
    if (id !== current) return;
    const typed = scene;
    const text = adopt(id, file);
    scene.inherit(typed);
    source.focus({ preventScroll: true });
    source.select();
    if (!document.execCommand("insertText", false, text)) source.setRangeText(text, 0, source.value.length, "end");
    edited();
    status("Reloaded from disk. Cmd-Z brings your text back.");
  } catch (error) { report(error); }
}

async function save(expected = version) {
  if (current === null) return;
  const id = current;
  try {
    const composed = await tagged();
    if (!composed) return;
    const result = await api(sceneURL(id), "PUT", { text: composed.text, version: expected });
    if (id !== current) return;
    savedText = composed.shown;
    version = result.version;
    showConflict(null);
    ++parseRun;
    showProblems(result.problems ?? []);
    status(`Saved ${id}.scene`);
    scenes = await api("/api/scenes");
    listScenes();
  } catch (error) {
    if (error.status === 409 && id === current) showConflict({ version: error.value.version });
    report(error);
  }
}

addEventListener("focus", checkDisk);
$("#reload").addEventListener("click", reload);
$("#overwrite").addEventListener("click", (event) => save(JSON.parse(event.target.dataset.version)));

picker.addEventListener("change", () => {
  const wanted = picker.value;
  picker.value = current ?? "";
  if (wanted === NEW_SCENE) {
    if (mayLeave()) {
      $("#newScene").returnValue = "";
      $("#newScene").showModal();
    }
  } else if (mayLeave()) open(wanted).catch(report);
});

$("#newScene").addEventListener("close", async (event) => {
  const dialog = event.target;
  const form = dialog.querySelector("form");
  if (dialog.returnValue !== "create") return;
  try {
    const input = Object.fromEntries(new FormData(form));
    const created = await api("/api/scenes", "POST", input);
    form.reset();
    scenes = await api("/api/scenes");
    await open(created.id);
  } catch (error) { report(error); }
});

// MARK: Faces

function markFace() {
  $("#faceHere").textContent = `At the cursor: ${shownFace ?? "not rendered yet"}`;
  for (const card of $("#faceList").querySelectorAll("[data-face]")) {
    card.setAttribute("aria-current", String(card.dataset.face === shownFace));
  }
}

/** Writes the face through the browser's editing, so Cmd-Z takes it back and the line keeps its id. */
async function useFace(name) {
  if (current === null) return;
  const id = current;
  const shown = source.value;
  const cursor = source.selectionStart;
  let edit;
  try {
    edit = await checkedFaceEdit(shown, cursor, name,
      (text) => api("/api/parse", "POST", { text }).then((result) => result.nodeLines));
  } catch (error) { return report(error); }
  if (id !== current || source.value !== shown) return report(new Error("The face was not set: the text changed meanwhile."));
  // The cursor stays on the same character, or at the end of the new face if it was inside what changed.
  const delta = edit.text.length - (edit.end - edit.start);
  const caret = cursor >= edit.end ? cursor + delta : cursor <= edit.start ? cursor : edit.start + edit.text.length;
  if (edit.text !== shown.slice(edit.start, edit.end)) replace({ ...edit, caret });
  await render();
  status(name === null ? "Face removed. Save with Cmd-S." : `(${name}) set on line ${edit.line}. Save with Cmd-S.`);
}

// MARK: Music

const showMusic = () => drawMusic($("#musicList"), music, auditioning, { use: useMood, assign, addMood, audition });

async function loadMusic() {
  music = await api("/api/music");
  showMusic();
}

function audition(item) {
  if (!sound) return report(new Error("The sound is not loaded yet."));
  if (auditioning === item.file) return sound.stopAudition();
  sound.audition(item.url, item.gainDb ?? 0, item.loops ?? false, () => {
    auditioning = null;
    showMusic();
  });
  // A refused start has already stopped it again.
  if (sound.trial) auditioning = item.file;
  showMusic();
}

/** Writes the direction through the browser's editing, so Cmd-Z takes it back and ids stay with their lines. */
async function useMood(mood) {
  if (current === null) return;
  const id = current;
  const shown = source.value;
  let edit;
  try {
    edit = await checkedMusicEdit(shown, source.selectionStart, mood,
      (text) => api("/api/parse", "POST", { text }).then((result) => result.nodeLines));
  } catch (error) { return report(error); }
  if (id !== current || source.value !== shown) {
    return report(new Error(`[music ${mood}] was not added: the text changed meanwhile.`));
  }
  source.focus({ preventScroll: true });
  source.setSelectionRange(edit.start, edit.end);
  if (!document.execCommand("insertText", false, edit.text)) {
    source.setRangeText(edit.text, edit.start, edit.end);
    edited();
  }
  source.setSelectionRange(edit.caret, edit.caret);
  cursorMoved();
  status(`[music ${mood}] added. Save with Cmd-S.`);
}

/** Writes a mood's track to `music-map.json`, then reloads what reads it. Returns whether it was written. */
async function setMood(mood, file) {
  try {
    await api("/api/music", "PUT", { version: music.version, mood, file });
  } catch (error) {
    if (error.status === 409) await loadMusic().catch(report);
    report(error.status === 409 ? new Error(`${error.message} The list is reloaded; try again.`) : error);
    return false;
  }
  // Written by now, so a failed reload is only reported.
  try {
    Object.assign(assets, await api("/api/assets"));
    await loadMusic();
    api("/api/syntax").then(fillSyntax).catch(report);
  } catch (error) { report(new Error(`music-map.json is saved, but reloading failed: ${error.message}`)); }
  return true;
}

async function assign(mood, file) {
  const scenesUsing = new Set(music.usage[mood] ?? []);
  if (source.value.includes(`[music ${mood}]`)) scenesUsing.add(current);
  const names = [...scenesUsing].sort().join(", ") || "none yet";
  if (!confirm(`This changes every scene that uses "${mood}": ${names}.\n\nChange its track?`)) return;
  if (await setMood(mood, file)) {
    status(`"${mood}" now plays ${file}. music-map.json saved.`);
    await render();
  }
}

async function addMood(track) {
  const name = prompt(`No mood plays ${track.key} yet. Name one (a-z, 0-9, . _ -):`,
    suggestMoodName(track.key, music.moods))?.trim().toLowerCase();
  if (!name) return;
  if (Object.hasOwn(music.moods, name)) return report(new Error(`"${name}" is already a mood.`));
  if (await setMood(name, track.file)) await useMood(name);
}

function togglePanel(panel, toggle) {
  const show = panel.hidden;
  for (const [other, button] of [["#syntax", "#syntaxToggle"], ["#music", "#musicToggle"], ["#faces", "#facesToggle"]]) {
    $(other).hidden = true;
    $(button).setAttribute("aria-pressed", "false");
  }
  panel.hidden = !show;
  toggle.setAttribute("aria-pressed", String(show));
  if ($("#music").hidden) sound?.stopAudition();
}

// MARK: Syntax library

function syntaxEntry({ name, detail, example, ownLine }) {
  const entry = document.createElement("div");
  entry.className = "entry";
  entry.append(Object.assign(document.createElement("strong"), { textContent: name }));
  if (detail) entry.append(Object.assign(document.createElement("p"), { textContent: detail }));
  entry.append(Object.assign(document.createElement("pre"), { textContent: example }));
  const button = (label, action) => {
    const node = Object.assign(document.createElement("button"), { textContent: label, type: "button" });
    node.addEventListener("click", action);
    entry.append(node);
  };
  button("Copy", () => navigator.clipboard.writeText(example).then(() => status("Copied."), report));
  button("Insert at cursor", () => insert(example, ownLine));
  entry.dataset.search = `${name} ${detail ?? ""} ${example}`.toLowerCase();
  return entry;
}

function fillSyntax(table) {
  const groups = new Map();
  const add = (group, item) => groups.set(group, [...(groups.get(group) ?? []), syntaxEntry(item)]);
  for (const c of table.constructs ?? []) {
    add(c.group, { name: c.name, detail: `${c.explanation} Pattern: ${c.pattern}`, example: c.example, ownLine: true });
  }
  for (const fact of table.facts ?? []) {
    add("Facts", { name: fact.id, detail: fact.explanation, example: fact.sample, ownLine: true });
  }
  for (const name of table.expressions ?? []) add("Expressions", { name, example: `(${name})` });
  for (const name of table.moods ?? []) add("Moods", { name, example: `[music ${name}]`, ownLine: true });
  for (const name of table.cues ?? []) add("Sound cues", { name, example: `[sound ${name}]`, ownLine: true });
  $("#syntaxList").replaceChildren(...[...groups].map(([name, entries]) => {
    const section = document.createElement("section");
    section.append(Object.assign(document.createElement("h3"), { textContent: name }), ...entries);
    return section;
  }));
}

$("#syntaxSearch").addEventListener("input", (event) => {
  const query = event.target.value.trim().toLowerCase();
  for (const section of $("#syntaxList").children) {
    let any = false;
    for (const entry of section.querySelectorAll(".entry")) {
      entry.hidden = !entry.dataset.search.includes(query);
      any ||= !entry.hidden;
    }
    section.hidden = !any;
  }
});

// MARK: Controls

source.addEventListener("input", edited);
for (const type of ["keyup", "click", "focus"]) source.addEventListener(type, cursorMoved);
source.addEventListener("keydown", (event) => {
  if (event.key === "Tab" && !event.shiftKey && !event.metaKey && !event.ctrlKey && !event.altKey) {
    event.preventDefault();
    insert("  ", false);
  }
});
addEventListener("keydown", (event) => {
  if (!(event.metaKey || event.ctrlKey)) return;
  if (event.key === "s") {
    event.preventDefault();
    save();
  } else if (event.key === "Enter") {
    event.preventDefault();
    render();
  }
});
addEventListener("beforeunload", (event) => {
  if (dirty()) event.preventDefault();
});
addEventListener("resize", fitPhone);
$("#save").addEventListener("click", () => save());
$("#render").addEventListener("click", () => render());
$("#replay").addEventListener("click", () => render({ play: true }));
$("#facts").addEventListener("change", () => render());

function showMute() {
  $("#mute").setAttribute("aria-pressed", String(settings.muted));
  $("#mute").textContent = settings.muted ? "Muted" : "Mute";
}

$("#mute").addEventListener("click", () => {
  settings.muted = !settings.muted;
  keep();
  sound?.setMuted(settings.muted);
  showMute();
});
$("#syntaxToggle").addEventListener("click", () => togglePanel($("#syntax"), $("#syntaxToggle")));
$("#facesToggle").addEventListener("click", () => togglePanel($("#faces"), $("#facesToggle")));
$("#musicToggle").addEventListener("click", () => {
  togglePanel($("#music"), $("#musicToggle"));
  if (!$("#music").hidden) loadMusic().catch(report);
});
addEventListener("focus", () => {
  if (!$("#music").hidden) loadMusic().catch(report);
});
$("#settingsToggle").addEventListener("click", () => $("#settings").showModal());
for (const input of $("#settings").querySelectorAll("input")) {
  input.checked = settings[input.name] === input.value;
  input.addEventListener("change", () => {
    settings[input.name] = input.value;
    keep();
  });
}

async function start() {
  showMute();
  try {
    assets = await api("/api/assets");
    sound = new Sound(assets.presentation.music.crossfadeSeconds, settings.muted);
    preview = new Preview($("#screen"), assets);
    drawFaces($("#faceList"), assets.sprites.full, assets.presentation.sprite.faceAnchor, useFace);
    fitPhone();
  } catch (error) { report(error); }
  api("/api/syntax").then(fillSyntax).catch(report);
  try {
    scenes = await api("/api/scenes");
    const first = scenes.find((item) => item.id === settings.scene) ?? scenes[0];
    if (first) await open(first.id);
    else listScenes();
  } catch (error) { report(error); }
}

start();
