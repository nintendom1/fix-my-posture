import Foundation

public struct NarrativeGrade: Codable, Equatable, Sendable {
    public let letter: String
    public let minimumScore: Double

    public init(letter: String, minimumScore: Double) {
        self.letter = letter
        self.minimumScore = minimumScore
    }
}

/// `story.json`: the scene order plus the scoring tables the host reads.
public struct NarrativeStory: Codable, Equatable, Sendable {
    /// Scene ids in story order.
    public let order: [SceneID]
    /// Strictly descending by `minimumScore` (best grade first). They need not reach down to 0: a week with no
    /// finished set earns no letter.
    public let grades: [NarrativeGrade]
    /// The letter for a week whose only finished set was a poor one. Optional in JSON.
    public let singlePoorSetGrade: String?
    public let familiarityWeights: [String: Double]
    public let placeholder: Bool
    /// Flags the scenes may set or read. Optional in JSON.
    public let flags: [NarrativeFlag]

    public init(order: [SceneID], grades: [NarrativeGrade], singlePoorSetGrade: String? = nil, familiarityWeights: [String: Double] = [:], placeholder: Bool = false, flags: [NarrativeFlag] = []) {
        self.order = order
        self.grades = grades
        self.singlePoorSetGrade = singlePoorSetGrade
        self.familiarityWeights = familiarityWeights
        self.placeholder = placeholder
        self.flags = flags
    }

    private enum CodingKeys: String, CodingKey { case order, grades, singlePoorSetGrade, familiarityWeights, placeholder, flags }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        order = try container.decode([SceneID].self, forKey: .order)
        grades = try container.decode([NarrativeGrade].self, forKey: .grades)
        singlePoorSetGrade = try container.decodeIfPresent(String.self, forKey: .singlePoorSetGrade)
        familiarityWeights = try container.decodeIfPresent([String: Double].self, forKey: .familiarityWeights) ?? [:]
        placeholder = try container.decodeIfPresent(Bool.self, forKey: .placeholder) ?? false
        flags = try container.decodeIfPresent([NarrativeFlag].self, forKey: .flags) ?? []
    }
}

/// A scene still carrying placeholder content. Reported, never thrown.
public struct NarrativePlaceholderScene: Equatable, Sendable {
    public let scene: SceneID
    public let title: String
    public let note: String?
}

public struct SceneLibraryLoadResult: Equatable, Sendable {
    public let library: SceneLibrary
    /// Every problem found (errors and warnings). Scene issue paths index into `library.scenes`.
    public let problems: [NarrativeIssue]

    public var hasErrors: Bool { problems.contains { $0.severity == .error } }
}

public struct SceneLibrary: Equatable, Sendable {
    public let story: NarrativeStory
    /// Decoded scenes in story order; scenes missing from the order follow, sorted by id.
    public let scenes: [NarrativeScene]

    public func scene(_ id: SceneID) -> NarrativeScene? { scenes.first { $0.id == id } }

    /// The scenes that still carry placeholder content. This only reports; it never throws.
    public var releaseProblems: [NarrativePlaceholderScene] {
        scenes.filter(\.placeholder).map { NarrativePlaceholderScene(scene: $0.id, title: $0.title, note: $0.placeholderNote) }
    }

    /// Bundles the library's scenes and flags with host-supplied characters into a script for validation.
    public func script(id: ScriptID, characters: [NarrativeCharacter]) -> NarrativeScript {
        NarrativeScript(id: id, characters: characters, flags: story.flags, scenes: scenes)
    }

    /// Reads one file per scene plus `story.json`, validating all of it and collecting every problem. A name
    /// ending `.scene` is screenplay text; any other is JSON.
    public static func load(
        sceneDataByName: [String: Data],
        storyData: Data,
        knownFactIDs: Set<FactID> = NarrativeFacts.standardFactIDs
    ) -> SceneLibraryLoadResult {
        var problems: [NarrativeIssue] = []

        var story: NarrativeStory?
        do {
            story = try JSONDecoder().decode(NarrativeStory.self, from: storyData)
        } catch {
            problems.append(NarrativeIssue(code: .decoding, path: "story", message: "story.json could not be decoded."))
        }

        var decoded: [NarrativeScene] = []
        for name in sceneDataByName.keys.sorted() {
            if name.hasSuffix(".scene") {
                let parsed = ScreenplayParser.parse(String(decoding: sceneDataByName[name] ?? Data(), as: UTF8.self))
                problems += parsed.problems.map {
                    NarrativeIssue(code: .decoding, path: "scenes.\(name):\($0.line):\($0.column)", message: $0.message, severity: $0.severity)
                }
                if !parsed.hasErrors, let scene = parsed.scene { decoded.append(scene) }
                continue
            }
            do {
                decoded.append(try JSONDecoder().decode(NarrativeScene.self, from: sceneDataByName[name] ?? Data()))
            } catch {
                problems.append(NarrativeIssue(code: .decoding, path: "scenes.\(name)", message: "Scene file \"\(name)\" could not be decoded."))
            }
        }

        let resolvedStory = story ?? NarrativeStory(order: [], grades: [])
        let rank = Dictionary(resolvedStory.order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let scenes = decoded.sorted { lhs, rhs in
            switch (rank[lhs.id], rank[rhs.id]) {
            case let (l?, r?): return l < r
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): return lhs.id.rawValue < rhs.id.rawValue
            }
        }

        NarrativeScriptValidator.validateScenes(
            scenes,
            charactersByID: nil,
            flagIDs: Set(resolvedStory.flags.map(\.id)),
            knownFactIDs: knownFactIDs,
            assetManifest: nil,
            issues: &problems
        )
        if let story { validate(story, scenes: scenes, issues: &problems) }
        validateFlags(resolvedStory.flags, issues: &problems)

        return SceneLibraryLoadResult(library: SceneLibrary(story: resolvedStory, scenes: scenes), problems: problems)
    }

    /// The same identifier-syntax and duplicate checks `NarrativeScriptValidator` applies to a script's flags,
    /// across both scopes, so a bad declaration is reported at load rather than only when the script is validated.
    private static func validateFlags(_ flags: [NarrativeFlag], issues: inout [NarrativeIssue]) {
        var seen = Set<FlagID>()
        for (index, flag) in flags.enumerated() {
            let path = "story.flags[\(index)].id"
            NarrativeScriptValidator.checkID(flag.id, path: path, into: &issues)
            if !seen.insert(flag.id).inserted {
                issues.append(NarrativeIssue(code: .duplicateID, path: path, message: "Flag id is duplicated."))
            }
        }
    }

    private static func validate(_ story: NarrativeStory, scenes: [NarrativeScene], issues: inout [NarrativeIssue]) {
        let known = Set(scenes.map(\.id))
        var seen = Set<SceneID>()
        for (index, id) in story.order.enumerated() {
            let path = "story.order[\(index)]"
            NarrativeScriptValidator.checkID(id, path: path, into: &issues)
            if !seen.insert(id).inserted {
                issues.append(NarrativeIssue(code: .duplicateID, path: path, message: "Scene id is listed twice in the story order."))
            }
            if !known.contains(id) {
                issues.append(NarrativeIssue(code: .missingScene, path: path, message: "Story order lists a scene that was not loaded."))
            }
        }
        for scene in scenes where !seen.contains(scene.id) {
            issues.append(NarrativeIssue(code: .sceneNotInOrder, path: "story.order", message: "Scene \"\(scene.id.rawValue)\" is not listed in the story order.", severity: .warning))
        }

        for (index, grade) in story.grades.enumerated() {
            NarrativeScriptValidator.checkRange(grade.minimumScore, 0...Double.greatestFiniteMagnitude, path: "story.grades[\(index)].minimumScore", into: &issues)
            if index > 0, !(grade.minimumScore < story.grades[index - 1].minimumScore) {
                issues.append(NarrativeIssue(code: .gradesNotSorted, path: "story.grades[\(index)].minimumScore", message: "Grades must be sorted strictly descending by minimum score."))
            }
        }

        for key in story.familiarityWeights.keys.sorted() {
            let weight = story.familiarityWeights[key] ?? 0
            if !weight.isFinite || weight < 0 {
                issues.append(NarrativeIssue(code: .invalidWeight, path: "story.familiarityWeights.\(key)", message: "Weight must be finite and not negative."))
            }
        }
    }
}
