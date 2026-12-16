// The one write the editor makes to `Resources/Music/music-map.json`: a story mood's track. Only the `storyMoods`
// object is rewritten, so every other byte of the file stays.

/** Mood names the parser accepts in `[music name]`, less the two words that mean something else. */
export const validMoodName = (name) => typeof name === "string" && /^[a-z0-9._-]{1,64}$/.test(name)
  && !["silence", "keep", "__proto__"].includes(name);

/** `[start, end)` of the value of the top-level key `key` in a JSON object's text, or null. */
function valueSpan(text, key) {
  let depth = 0;
  let start = -1;
  const tokens = /"(?:\\.|[^"\\])*"(\s*:)?|[{}[\]]|,/g;
  for (let token = tokens.exec(text); token; token = tokens.exec(text)) {
    const [value, colon] = token;
    if (value === "{" || value === "[") depth += 1;
    else if (value === "}" || value === "]") {
      depth -= 1;
      if (start >= 0 && depth === 1) return [start, token.index + 1];
    } else if (colon && depth === 1 && JSON.parse(value.slice(0, -colon.length)) === key) {
      start = tokens.lastIndex + /^\s*/.exec(text.slice(tokens.lastIndex))[0].length;
      if (text[start] !== "{") return null;
    }
  }
  return null;
}

/** The map's text with `mood` playing `file`. */
export function withStoryMood(text, mood, file) {
  const span = valueSpan(text, "storyMoods");
  if (!span) throw new Error("music-map.json has no storyMoods object.");
  const [start, end] = span;
  const moods = { ...JSON.parse(text.slice(start, end)), [mood]: file };
  const sorted = Object.fromEntries(Object.entries(moods).sort(([a], [b]) => (a < b ? -1 : 1)));
  const indent = /[ \t]*$/.exec(/[^\n]*$/.exec(text.slice(0, text.lastIndexOf('"storyMoods"', start)))[0])[0];
  const newline = text.includes("\r\n") ? "\r\n" : "\n";
  const object = JSON.stringify(sorted, null, 2).replaceAll("\n", `${newline}${indent}`);
  return text.slice(0, start) + object + text.slice(end);
}

/** The moods a scene's `[music …]` directions name. */
export function moodsIn(scene) {
  const direction = /^[ \t]*\[\s*music +([a-z0-9._-]+)\s*\](?:[ \t]*(?: {2}|\t)#\S+)?[ \t\r]*$/gm;
  return new Set([...scene.matchAll(direction)].map((match) => match[1]).filter((mood) => mood !== "keep"));
}
