import { highlight } from "./highlight.mjs";
import { SceneDocument } from "./lines.mjs";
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
let problems = [];
let assets = null;
let preview = null;
let sound = null;
let renderRun = 0;
let parseRun = 0;
let parseTimer;
let renderTimer;
let shownLine = null;

async function api(path, method = "GET", body) {
  const response = await fetch(path, {
    method,
    headers: method === "GET" ? {} : { "Content-Type": "application/json", "X-Story-Editor": "1" },
    body: body && JSON.stringify(body),
  });
  const value = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(value.error ?? `HTTP ${response.status}`);
  return value;
}

function status(message, isError = false) {
  $("#status").textContent = message;
  $("#status").classList.toggle("error", isError);
}

const report = (error) => status(error.message, true);
const dirty = () => current !== null && source.value !== savedText;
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

async function check() {
  const run = ++parseRun;
  try {
    const result = await api("/api/parse", "POST", { text: scene.compose() });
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
  const request = { text: scene.compose(), facts: facts(), picks: {}, line };
  try {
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
    sound.music(assets.moods[box.mood] ?? null, assets.moodGains[box.mood]);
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
  picker.replaceChildren(...options, new Option("New scene…", NEW_SCENE));
  picker.value = current ?? "";
  $("#unplayed").hidden = scenes.find((item) => item.id === current)?.played !== false;
}

async function open(id) {
  const { text } = await api(`/api/scenes/${encodeURIComponent(id)}`);
  current = id;
  settings.scene = id;
  keep();
  scene = new SceneDocument(text, { sceneID: id });
  source.value = scene.text;
  savedText = scene.text;
  source.setSelectionRange(0, 0);
  $("#editorScroll").scrollTop = 0;
  shownLine = null;
  status("");
  listScenes();
  showProblems([]);
  await check();
  if (settings.renderMode === "live") await render();
}

const mayLeave = () => !dirty() || confirm("This scene has unsaved changes. Leave them behind?");

async function save() {
  if (current === null) return;
  const id = current;
  const shown = source.value;
  try {
    const result = await api(`/api/scenes/${encodeURIComponent(id)}`, "PUT", { text: scene.compose() });
    if (id !== current) return;
    savedText = shown;
    ++parseRun;
    showProblems(result.problems ?? []);
    status(`Saved ${id}.scene`);
    scenes = await api("/api/scenes");
    listScenes();
  } catch (error) { report(error); }
}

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
$("#save").addEventListener("click", save);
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
$("#syntaxToggle").addEventListener("click", () => {
  const panel = $("#syntax");
  panel.hidden = !panel.hidden;
  $("#syntaxToggle").setAttribute("aria-pressed", String(!panel.hidden));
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
