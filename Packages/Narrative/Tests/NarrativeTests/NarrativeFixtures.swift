import Foundation
@testable import Narrative

enum NarrativeFixtures {
    static let twoSceneScript = #"""
    {
      "version": 1,
      "id": "morning_story",
      "characters": [{
        "id": "mika",
        "allowedExpressions": ["calm", "happy"],
        "defaultExpression": "calm",
        "portrait": "mika_portrait",
        "expressionAssets": [
          {"expression": "calm", "asset": "mika_calm"},
          {"expression": "happy", "asset": "mika_happy"}
        ]
      }],
      "flags": [
        {"id": "met_today", "scope": "player"},
        {"id": "loop_seen", "scope": "loop"}
      ],
      "scenes": [
        {
          "id": "opening",
          "kind": "intro",
          "order": 0,
          "title": "Opening",
          "entry": "intro",
          "nodes": [
            {"type": "line", "id": "intro", "speaker": "mika", "expression": "calm", "text": "Welcome back.", "audio": "hello"},
            {"type": "checkpoint", "id": "mark", "checkpointID": "after_intro"},
            {"type": "branch", "id": "check", "condition": {"type": "fact", "fact": "workouts_this_week", "comparison": "greaterThanOrEqual", "value": 3}, "thenTarget": "finish", "elseTarget": "set_done"},
            {"type": "setFlag", "id": "set_done", "flag": "met_today", "value": true},
            {"type": "line", "id": "finish", "speaker": "mika", "expression": "happy", "text": "Good work."},
            {"type": "jump", "id": "to_outro", "target": {"scene": "outro", "node": "outro_line"}}
          ]
        },
        {
          "id": "outro",
          "kind": "progression",
          "order": 0,
          "title": "Outro",
          "entry": "outro_line",
          "nodes": [
            {"type": "line", "id": "outro_line", "speaker": "mika", "expression": "calm", "text": "See you soon."},
            {"type": "end", "id": "outro_end"}
          ]
        }
      ]
    }
    """#

    static let mikaCharacter = #"[{"id":"mika","allowedExpressions":["calm"],"defaultExpression":"calm","expressionAssets":[{"expression":"calm","asset":"calm_asset"}]}]"#

    static func script(nodes: String, characters: String = "[]", flags: String = "[]", version: Int = 1, sceneExtras: String = #""kind":"intro","order":0,"title":"Scene","#) -> String {
        "{\"version\":\(version),\"id\":\"test_script\",\"characters\":\(characters),\"flags\":\(flags),\"scenes\":[{\"id\":\"scene\",\(sceneExtras)\"entry\":\"entry\",\"nodes\":\(nodes)}]}"
    }

    static func load(_ json: String, manifest: NarrativeAssetManifest? = nil, knownFacts: Set<FactID> = NarrativeFacts.standardFactIDs) -> NarrativeLoadResult {
        NarrativeScriptLoader.load(Data(json.utf8), assetManifest: manifest, knownFactIDs: knownFacts)
    }

    /// Reads a JSON file from Tests/NarrativeTests/Fixtures.
    static func fixtureData(_ name: String, file: String = #filePath) throws -> Data {
        let url = URL(fileURLWithPath: file).deletingLastPathComponent().appendingPathComponent("Fixtures").appendingPathComponent(name)
        return try Data(contentsOf: url)
    }
}
