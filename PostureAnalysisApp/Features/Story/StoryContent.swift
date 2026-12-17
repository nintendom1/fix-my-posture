import Foundation
import Narrative
import StoryProgress

/// The story's scenes, validated and ready to play, plus the labels shown above each speaker's lines.
struct StoryContent {
    static let scriptID = ScriptID(rawValue: "re-mamoritai")
    /// The labels used when `story.json` has no `speakerNames`: the player is "Me" and the companion has none.
    static let defaultSpeakerNames = ["me": "Me"]

    let script: NarrativeValidatedScript
    let library: SceneLibrary
    /// Speaker id to label. A speaker that is missing, or `null` in `story.json`, has no label.
    let speakerNames: [String: String]
    /// Every problem found while loading, errors and warnings, as short text for the developer.
    let problems: [String]

    var sceneIDs: [String] { library.scenes.map(\.id.rawValue) }

    func hasScene(_ id: String) -> Bool { library.scene(SceneID(rawValue: id)) != nil }

    /// Every mood a scene's music node names.
    var moodsUsed: Set<String> {
        var moods = Set<String>()
        for scene in library.scenes {
            for case .music(_, let mood?, _) in scene.nodes { moods.insert(mood.rawValue) }
        }
        return moods
    }

    /// Moods scenes use that `map.storyMoods` does not list (`silence` needs no entry), sorted. Empty means every
    /// scene's music will play.
    func unmappedMoods(in map: MusicMap) -> [String] {
        moodsUsed.filter { $0 != StoryMoodName.silence && map.storyMoods[$0] == nil }.sorted()
    }

    /// The characters scenes may name. She wears any of the shipped faces; the player has no sprite.
    static var characters: [NarrativeCharacter] {
        [character("companion", expressions: RePhaseArt.expressions), character("me", expressions: ["normal"])]
    }

    /// Each expression maps to an asset id, so the runtime keeps the face a line asks for instead of falling back to
    /// the default one. The art itself is drawn by `CompanionSpriteView`, which finds it by expression name.
    private static func character(_ id: String, expressions: [String]) -> NarrativeCharacter {
        NarrativeCharacter(
            id: CharacterID(rawValue: id),
            allowedExpressions: expressions.map { ExpressionID(rawValue: $0) },
            defaultExpression: ExpressionID(rawValue: "normal"),
            expressionAssets: expressions.map {
                NarrativeExpressionAsset(expression: ExpressionID(rawValue: $0), asset: AssetRef(rawValue: "\(id).\($0)"))
            }
        )
    }

    /// Builds the content from scene files (by file name) and `story.json`. Nil when the story cannot be played at
    /// all: no scenes, or an error in a scene or in the order.
    static func make(sceneData: [String: Data], storyData: Data) -> StoryContent? {
        let loaded = SceneLibrary.load(sceneDataByName: sceneData, storyData: storyData)
        var problems = loaded.problems.map { "\($0.severity.rawValue): \($0.path): \($0.message)" }
        guard !loaded.library.scenes.isEmpty, !loaded.hasErrors else { return nil }
        let validation = NarrativeScriptValidator.validate(loaded.library.script(id: scriptID, characters: characters))
        problems += validation.issues.filter { $0.severity == .error }.map { "error: \($0.path): \($0.message)" }
        guard let validated = validation.validatedScript else { return nil }
        return StoryContent(
            script: validated,
            library: loaded.library,
            speakerNames: speakerNames(in: storyData),
            problems: problems
        )
    }

    /// Reads `story.json` and `scenes/*.scene` from the `Story` folder of the app bundle. Nil when it is not there.
    static func bundled(bundle: Bundle = .main) -> StoryContent? {
        let folder = bundle.bundleURL.appendingPathComponent("Story", isDirectory: true)
        guard let storyData = try? Data(contentsOf: folder.appendingPathComponent("story.json")) else { return nil }
        let scenesFolder = folder.appendingPathComponent("scenes", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: scenesFolder.path)) ?? []
        var sceneData: [String: Data] = [:]
        for name in names where name.hasSuffix(".scene") {
            sceneData[name] = try? Data(contentsOf: scenesFolder.appendingPathComponent(name))
        }
        return make(sceneData: sceneData, storyData: storyData)
    }

    private struct SpeakerNamesFile: Decodable {
        struct Name: Decodable {
            let value: String?
            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                value = container.decodeNil() ? nil : try container.decode(String.self)
            }
        }

        let speakerNames: [String: Name]?
    }

    static func speakerNames(in storyData: Data) -> [String: String] {
        guard let file = try? JSONDecoder().decode(SpeakerNamesFile.self, from: storyData),
              let names = file.speakerNames else { return defaultSpeakerNames }
        return names.compactMapValues { $0.value }
    }
}
