import Foundation

public struct NarrativeFlag: Codable, Equatable, Sendable {
    public let id: FlagID
    public let scope: MemoryScope

    public init(id: FlagID, scope: MemoryScope) {
        self.id = id
        self.scope = scope
    }
}

public struct NarrativeExpressionAsset: Codable, Equatable, Sendable {
    public let expression: ExpressionID
    public let asset: AssetRef

    public init(expression: ExpressionID, asset: AssetRef) {
        self.expression = expression
        self.asset = asset
    }
}

public struct NarrativeCharacter: Codable, Equatable, Sendable {
    public let id: CharacterID
    public let allowedExpressions: [ExpressionID]
    public let defaultExpression: ExpressionID
    public let portrait: AssetRef?
    public let expressionAssets: [NarrativeExpressionAsset]

    public init(
        id: CharacterID,
        allowedExpressions: [ExpressionID],
        defaultExpression: ExpressionID,
        portrait: AssetRef? = nil,
        expressionAssets: [NarrativeExpressionAsset] = []
    ) {
        self.id = id
        self.allowedExpressions = allowedExpressions
        self.defaultExpression = defaultExpression
        self.portrait = portrait
        self.expressionAssets = expressionAssets
    }

    public func asset(for expression: ExpressionID) -> AssetRef? {
        expressionAssets.first(where: { $0.expression == expression })?.asset
    }
}

public struct NarrativeTarget: Codable, Equatable, Sendable {
    public let scene: SceneID
    public let node: NodeID

    public init(scene: SceneID, node: NodeID) {
        self.scene = scene
        self.node = node
    }
}

// MARK: - Stage directions

public enum NarrativeSpriteArt: String, Codable, Equatable, Sendable { case full, chibi }

public enum NarrativeStageEffect: String, Codable, Equatable, Sendable { case none, flare, dissolve, zoomToFace }

/// Backdrop framing. `focus` is 0...1, `blur` is 0...20, and `scale` is a positive zoom factor.
public struct NarrativeBackdrop: Codable, Equatable, Sendable {
    public let focus: Double
    public let blur: Double
    public let scale: Double

    public init(focus: Double = 0, blur: Double = 0, scale: Double = 1) {
        self.focus = focus
        self.blur = blur
        self.scale = scale
    }

    private enum CodingKeys: String, CodingKey { case focus, blur, scale }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        focus = try container.decodeIfPresent(Double.self, forKey: .focus) ?? 0
        blur = try container.decodeIfPresent(Double.self, forKey: .blur) ?? 0
        scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1
    }
}

/// Sprite state. `expression` and `outfit` are opaque strings: the app owns the art and its names.
/// `x` is -1...1 across the stage, `scale` is 0.5...3, and `blur` is 0...20.
public struct NarrativeSprite: Codable, Equatable, Sendable {
    public let art: NarrativeSpriteArt
    public let visible: Bool
    public let expression: String
    public let outfit: String?
    public let x: Double
    public let scale: Double
    public let blur: Double

    public init(
        art: NarrativeSpriteArt = .full,
        visible: Bool = true,
        expression: String,
        outfit: String? = nil,
        x: Double = 0,
        scale: Double = 1,
        blur: Double = 0
    ) {
        self.art = art
        self.visible = visible
        self.expression = expression
        self.outfit = outfit
        self.x = x
        self.scale = scale
        self.blur = blur
    }

    private enum CodingKeys: String, CodingKey { case art, visible, expression, outfit, x, scale, blur }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        art = try container.decodeIfPresent(NarrativeSpriteArt.self, forKey: .art) ?? .full
        visible = try container.decodeIfPresent(Bool.self, forKey: .visible) ?? true
        expression = try container.decode(String.self, forKey: .expression)
        outfit = try container.decodeIfPresent(String.self, forKey: .outfit)
        x = try container.decodeIfPresent(Double.self, forKey: .x) ?? 0
        scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1
        blur = try container.decodeIfPresent(Double.self, forKey: .blur) ?? 0
    }
}

/// One staging beat: where the backdrop and sprite end up, and the transition effect that gets them there.
public struct NarrativeStage: Codable, Equatable, Sendable {
    public let backdrop: NarrativeBackdrop
    public let sprite: NarrativeSprite
    public let effect: NarrativeStageEffect
    /// Seconds, 0...5.
    public let duration: Double

    public init(backdrop: NarrativeBackdrop, sprite: NarrativeSprite, effect: NarrativeStageEffect = .none, duration: Double = 0) {
        self.backdrop = backdrop
        self.sprite = sprite
        self.effect = effect
        self.duration = duration
    }
}

// MARK: - Nodes

/// Nodes without an explicit `next` continue to the following node in the scene's array.
public indirect enum NarrativeNode: Equatable, Sendable {
    case line(id: NodeID, speaker: CharacterID, expression: ExpressionID, text: String, audio: AudioRef?)
    case branch(id: NodeID, condition: NarrativeCondition, thenTarget: NodeID?, elseTarget: NodeID?)
    case setFlag(id: NodeID, flag: FlagID, value: Bool)
    case checkpoint(id: NodeID, checkpointID: CheckpointID)
    case jump(id: NodeID, target: NarrativeTarget?)
    case end(id: NodeID)
    case stage(id: NodeID, stage: NarrativeStage, next: NodeID?)
    /// A nil track keeps whatever is playing.
    case music(id: NodeID, track: AudioRef?, next: NodeID?)
    case sound(id: NodeID, cue: CueID, next: NodeID?)
    case wait(id: NodeID, seconds: Double, next: NodeID?)
    /// A node whose `type` this package does not support (including the removed `choice`). It decodes so the
    /// validator can report it; it can never reach the runtime.
    case unsupported(id: NodeID, kind: String)

    public var id: NodeID {
        switch self {
        case let .line(id, _, _, _, _), let .branch(id, _, _, _), let .setFlag(id, _, _),
             let .checkpoint(id, _), let .jump(id, _), let .end(id), let .stage(id, _, _),
             let .music(id, _, _), let .sound(id, _, _), let .wait(id, _, _), let .unsupported(id, _): id
        }
    }
}

extension NarrativeNode: Codable {
    private enum CodingKeys: String, CodingKey {
        case type, id, speaker, expression, text, audio, condition, thenTarget, elseTarget, flag, value,
             checkpointID, target, backdrop, sprite, effect, duration, next, track, cue, seconds
    }

    private enum Kind: String { case line, branch, setFlag, checkpoint, jump, end, stage, music, sound, wait }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(NodeID.self, forKey: .id)
        let typeName = try container.decode(String.self, forKey: .type)
        guard let kind = Kind(rawValue: typeName) else {
            self = .unsupported(id: id, kind: typeName)
            return
        }
        switch kind {
        case .line:
            self = .line(
                id: id,
                speaker: try container.decode(CharacterID.self, forKey: .speaker),
                expression: try container.decode(ExpressionID.self, forKey: .expression),
                text: try container.decode(String.self, forKey: .text),
                audio: try container.decodeIfPresent(AudioRef.self, forKey: .audio)
            )
        case .branch:
            self = .branch(
                id: id,
                condition: try container.decode(NarrativeCondition.self, forKey: .condition),
                thenTarget: try container.decodeIfPresent(NodeID.self, forKey: .thenTarget),
                elseTarget: try container.decodeIfPresent(NodeID.self, forKey: .elseTarget)
            )
        case .setFlag:
            self = .setFlag(id: id, flag: try container.decode(FlagID.self, forKey: .flag), value: try container.decode(Bool.self, forKey: .value))
        case .checkpoint:
            self = .checkpoint(id: id, checkpointID: try container.decode(CheckpointID.self, forKey: .checkpointID))
        case .jump:
            self = .jump(id: id, target: try container.decodeIfPresent(NarrativeTarget.self, forKey: .target))
        case .end:
            self = .end(id: id)
        case .stage:
            let stage = NarrativeStage(
                backdrop: try container.decode(NarrativeBackdrop.self, forKey: .backdrop),
                sprite: try container.decode(NarrativeSprite.self, forKey: .sprite),
                effect: try container.decodeIfPresent(NarrativeStageEffect.self, forKey: .effect) ?? .none,
                duration: try container.decodeIfPresent(Double.self, forKey: .duration) ?? 0
            )
            self = .stage(id: id, stage: stage, next: try container.decodeIfPresent(NodeID.self, forKey: .next))
        case .music:
            self = .music(id: id, track: try container.decodeIfPresent(AudioRef.self, forKey: .track), next: try container.decodeIfPresent(NodeID.self, forKey: .next))
        case .sound:
            self = .sound(id: id, cue: try container.decode(CueID.self, forKey: .cue), next: try container.decodeIfPresent(NodeID.self, forKey: .next))
        case .wait:
            self = .wait(id: id, seconds: try container.decode(Double.self, forKey: .seconds), next: try container.decodeIfPresent(NodeID.self, forKey: .next))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        switch self {
        case let .line(_, speaker, expression, text, audio):
            try container.encode(Kind.line.rawValue, forKey: .type)
            try container.encode(speaker, forKey: .speaker)
            try container.encode(expression, forKey: .expression)
            try container.encode(text, forKey: .text)
            try container.encodeIfPresent(audio, forKey: .audio)
        case let .branch(_, condition, thenTarget, elseTarget):
            try container.encode(Kind.branch.rawValue, forKey: .type)
            try container.encode(condition, forKey: .condition)
            try container.encodeIfPresent(thenTarget, forKey: .thenTarget)
            try container.encodeIfPresent(elseTarget, forKey: .elseTarget)
        case let .setFlag(_, flag, value):
            try container.encode(Kind.setFlag.rawValue, forKey: .type)
            try container.encode(flag, forKey: .flag)
            try container.encode(value, forKey: .value)
        case let .checkpoint(_, checkpointID):
            try container.encode(Kind.checkpoint.rawValue, forKey: .type)
            try container.encode(checkpointID, forKey: .checkpointID)
        case let .jump(_, target):
            try container.encode(Kind.jump.rawValue, forKey: .type)
            try container.encodeIfPresent(target, forKey: .target)
        case .end:
            try container.encode(Kind.end.rawValue, forKey: .type)
        case let .stage(_, stage, next):
            try container.encode(Kind.stage.rawValue, forKey: .type)
            try container.encode(stage.backdrop, forKey: .backdrop)
            try container.encode(stage.sprite, forKey: .sprite)
            try container.encode(stage.effect, forKey: .effect)
            try container.encode(stage.duration, forKey: .duration)
            try container.encodeIfPresent(next, forKey: .next)
        case let .music(_, track, next):
            try container.encode(Kind.music.rawValue, forKey: .type)
            try container.encodeIfPresent(track, forKey: .track)
            try container.encodeIfPresent(next, forKey: .next)
        case let .sound(_, cue, next):
            try container.encode(Kind.sound.rawValue, forKey: .type)
            try container.encode(cue, forKey: .cue)
            try container.encodeIfPresent(next, forKey: .next)
        case let .wait(_, seconds, next):
            try container.encode(Kind.wait.rawValue, forKey: .type)
            try container.encode(seconds, forKey: .seconds)
            try container.encodeIfPresent(next, forKey: .next)
        case let .unsupported(_, kind):
            try container.encode(kind, forKey: .type)
        }
    }
}

// MARK: - Scenes

public struct NarrativeSceneKind: RawRepresentable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let intro = NarrativeSceneKind(rawValue: "intro")
    public static let progression = NarrativeSceneKind(rawValue: "progression")
    public static let amnesia = NarrativeSceneKind(rawValue: "amnesia")
    public static let repeatable = NarrativeSceneKind(rawValue: "repeatable")
    public static let postWorkout = NarrativeSceneKind(rawValue: "postWorkout")
    public static let ending = NarrativeSceneKind(rawValue: "ending")
    public static let known: Set<NarrativeSceneKind> = [.intro, .progression, .amnesia, .repeatable, .postWorkout, .ending]

    public var isKnown: Bool { Self.known.contains(self) }
    public var description: String { rawValue }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public struct NarrativeScene: Codable, Equatable, Sendable {
    public let id: SceneID
    public let kind: NarrativeSceneKind
    public let order: Int
    public let title: String
    public let placeholder: Bool
    public let placeholderNote: String?
    public let condition: NarrativeCondition?
    public let entry: NodeID
    public let nodes: [NarrativeNode]

    public init(
        id: SceneID,
        kind: NarrativeSceneKind = .progression,
        order: Int = 0,
        title: String = "",
        placeholder: Bool = false,
        placeholderNote: String? = nil,
        condition: NarrativeCondition? = nil,
        entry: NodeID,
        nodes: [NarrativeNode]
    ) {
        self.id = id
        self.kind = kind
        self.order = order
        self.title = title
        self.placeholder = placeholder
        self.placeholderNote = placeholderNote
        self.condition = condition
        self.entry = entry
        self.nodes = nodes
    }

    private enum CodingKeys: String, CodingKey { case id, kind, order, title, placeholder, placeholderNote, condition, entry, nodes }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(SceneID.self, forKey: .id)
        kind = try container.decode(NarrativeSceneKind.self, forKey: .kind)
        order = try container.decode(Int.self, forKey: .order)
        title = try container.decode(String.self, forKey: .title)
        placeholder = try container.decodeIfPresent(Bool.self, forKey: .placeholder) ?? false
        placeholderNote = try container.decodeIfPresent(String.self, forKey: .placeholderNote)
        condition = try container.decodeIfPresent(NarrativeCondition.self, forKey: .condition)
        entry = try container.decode(NodeID.self, forKey: .entry)
        nodes = try container.decode([NarrativeNode].self, forKey: .nodes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(order, forKey: .order)
        try container.encode(title, forKey: .title)
        try container.encode(placeholder, forKey: .placeholder)
        try container.encodeIfPresent(placeholderNote, forKey: .placeholderNote)
        try container.encodeIfPresent(condition, forKey: .condition)
        try container.encode(entry, forKey: .entry)
        try container.encode(nodes, forKey: .nodes)
    }
}

public struct NarrativeScript: Codable, Equatable, Sendable {
    public static let supportedVersion = 1

    public let version: Int
    public let id: ScriptID
    public let characters: [NarrativeCharacter]
    public let flags: [NarrativeFlag]
    public let scenes: [NarrativeScene]

    public init(version: Int = NarrativeScript.supportedVersion, id: ScriptID, characters: [NarrativeCharacter], flags: [NarrativeFlag] = [], scenes: [NarrativeScene]) {
        self.version = version
        self.id = id
        self.characters = characters
        self.flags = flags
        self.scenes = scenes
    }
}

public struct NarrativeAssetManifest: Codable, Equatable, Sendable {
    public let portraitsAndExpressions: Set<AssetRef>
    public let audio: Set<AudioRef>

    public init(portraitsAndExpressions: Set<AssetRef>, audio: Set<AudioRef>) {
        self.portraitsAndExpressions = portraitsAndExpressions
        self.audio = audio
    }

    public func contains(_ asset: AssetRef) -> Bool { portraitsAndExpressions.contains(asset) }
    public func contains(_ ref: AudioRef) -> Bool { audio.contains(ref) }
}

public enum CompanionPresentationKind: String, Codable, Equatable, Sendable { case sceneLine, callout }

public enum NarrativeDismissal: Equatable, Sendable {
    case tap
    case auto(seconds: Double)
}

extension NarrativeDismissal: Codable {
    private enum CodingKeys: String, CodingKey { case type, seconds }
    private enum Kind: String, Codable { case tap, auto }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .type) {
        case .tap: self = .tap
        case .auto: self = .auto(seconds: try container.decode(Double.self, forKey: .seconds))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .tap: try container.encode(Kind.tap, forKey: .type)
        case let .auto(seconds):
            try container.encode(Kind.auto, forKey: .type)
            try container.encode(seconds, forKey: .seconds)
        }
    }
}

public struct CompanionPresentation: Codable, Equatable, Sendable {
    public let character: CharacterID
    public let expression: ExpressionID
    public let expressionAsset: AssetRef?
    public let text: String?
    public let audio: AudioRef?
    public let kind: CompanionPresentationKind
    public let blocking: Bool
    public let dismissal: NarrativeDismissal
    public let cueID: CueID?

    public init(character: CharacterID, expression: ExpressionID, expressionAsset: AssetRef? = nil, text: String?, audio: AudioRef? = nil, kind: CompanionPresentationKind, blocking: Bool, dismissal: NarrativeDismissal, cueID: CueID? = nil) {
        self.character = character
        self.expression = expression
        self.expressionAsset = expressionAsset
        self.text = text
        self.audio = audio
        self.kind = kind
        self.blocking = blocking
        self.dismissal = dismissal
        self.cueID = cueID
    }
}

public enum CompanionCallout {
    /// Builds a non-blocking future coaching presentation. It has no app or playback dependencies.
    public static func make(character: CharacterID, expression: ExpressionID, cueID: CueID, text: String, dismissal: NarrativeDismissal = .auto(seconds: 4)) -> CompanionPresentation {
        CompanionPresentation(character: character, expression: expression, text: text, kind: .callout, blocking: false, dismissal: dismissal, cueID: cueID)
    }
}
