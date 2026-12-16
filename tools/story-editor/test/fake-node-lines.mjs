// Stands in for the parser's `nodeLines` where the tests run without Swift. Good for the fixtures only; the real
// rule is `ScreenplayParser`'s, which real-parser.test.mjs exercises.

export function fakeNodeLines(text) {
  let randomIndent = null;
  let header = true;
  return text.replace(/\r\n?/g, "\n").split("\n").flatMap((line, index) => {
    const trimmed = line.replace(/\s{2,}#\S+$/, "").trim();
    if (trimmed === "" || trimmed.startsWith("//")) return [];
    const indent = line.length - line.trimStart().length;
    if (randomIndent !== null && indent > randomIndent) return [];
    randomIndent = null;
    if (header && /^(scene |order \d|note:|when )/.test(trimmed)) return [];
    header = false;
    if (trimmed === "else:" || trimmed.startsWith("== ")) return [];
    if (/^random\b.*:$/.test(trimmed)) randomIndent = indent;
    return [index + 1];
  });
}
