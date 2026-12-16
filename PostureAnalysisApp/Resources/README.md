# Resources

Bundled, non-code files. `Music/`, `Art/` and `Story/` are each a folder reference in the Xcode project, so they land in the
app bundle as top-level folders `Music`, `Art` and `Story`, and new files inside them need no project edits.

- `Music/`: music tracks and `music-map.json` (see `Design/Audio/SOURCES.md`).
- `Art/`: rendered sprite layers and gym backdrops (see `Design/RePhase/SOURCES.md`).
- `Story/`: the story scenes (`.scene` screenplay files), `story.json` and the presentation numbers (see `docs/story.md`).

A new top-level folder needs its own folder reference. Do **not** reference this `Resources` folder itself: an app bundle
with a top-level folder named `Resources` fails to install on iOS ("Missing bundle ID").
