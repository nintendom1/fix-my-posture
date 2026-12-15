#if DEBUG
import Foundation

/// A small JSON value, so command replies can carry arbitrary structured data without a type per command.
enum AgentJSON: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([AgentJSON])
    case object([String: AgentJSON])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([AgentJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: AgentJSON].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

extension AgentJSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral,
                     ExpressibleByFloatLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    init(stringLiteral value: String) { self = .string(value) }
    init(integerLiteral value: Int) { self = .int(value) }
    init(booleanLiteral value: Bool) { self = .bool(value) }
    init(floatLiteral value: Double) { self = .double(value) }
    init(arrayLiteral elements: AgentJSON...) { self = .array(elements) }
    init(dictionaryLiteral elements: (String, AgentJSON)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}

/// One request, written by the tooling to `inbox/<n>.json`.
struct AgentCommand: Codable, Equatable {
    var command: String
    /// `route`: a route name such as `progress` or `settings`, or `root` / `dismiss`.
    var route: String?
    /// `action`: the action name, with its single argument in `argument`.
    var action: String?
    var argument: String?
    /// `animation`: the timeline name and the time in seconds to draw it at.
    var timeline: String?
    var time: Double?
    /// `setNow`: the new current date; omitted returns the clock to real time.
    var date: Date?

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

/// One reply, written by the app to `outbox/<n>.json`.
struct AgentResponse: Codable, Equatable {
    var n: String
    var command: String
    var ok: Bool
    /// False for commands that exist but are not wired yet (animation, story, audio before its package).
    var supported: Bool?
    var error: String?
    var data: [String: AgentJSON]?
    /// Files written next to this reply, such as the screenshot PNG, relative to the outbox.
    var files: [String]?

    static func success(n: String, command: String, data: [String: AgentJSON] = [:],
                        files: [String]? = nil) -> AgentResponse {
        AgentResponse(n: n, command: command, ok: true, supported: nil, error: nil, data: data, files: files)
    }

    static func failure(n: String, command: String, _ message: String) -> AgentResponse {
        AgentResponse(n: n, command: command, ok: false, supported: nil, error: message, data: nil, files: nil)
    }

    static func unsupported(n: String, command: String, note: String) -> AgentResponse {
        AgentResponse(n: n, command: command, ok: true, supported: false, error: nil,
                      data: ["note": .string(note)], files: nil)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()
}

/// The `FMP_AGENT` launch JSON. Every key is optional.
struct AgentLaunchConfig: Codable, Equatable {
    static let environmentKey = "FMP_AGENT"
    static let defaultAudioGain = 0.15

    /// Uses a separate store folder and preferences suite and schedules no notifications.
    var sandbox: Bool
    /// With `sandbox`, a seed starts the sandbox empty; the number labels that fresh start.
    var seed: Int?
    /// The frozen start time for the app's clock.
    var now: Date?
    var route: String?
    var skipOpening: Bool
    var reduceMotion: Bool
    /// A `DynamicTypeSize` case name such as `large` or `accessibility3`.
    var textSize: String?
    /// 0...1 volume multiplier for any sound the app plays under the bridge.
    var audioGain: Double

    init(sandbox: Bool = false, seed: Int? = nil, now: Date? = nil, route: String? = nil, skipOpening: Bool = false,
         reduceMotion: Bool = false, textSize: String? = nil, audioGain: Double = AgentLaunchConfig.defaultAudioGain) {
        self.sandbox = sandbox
        self.seed = seed
        self.now = now
        self.route = route
        self.skipOpening = skipOpening
        self.reduceMotion = reduceMotion
        self.textSize = textSize
        self.audioGain = min(max(audioGain, 0), 1)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            sandbox: try container.decodeIfPresent(Bool.self, forKey: .sandbox) ?? false,
            seed: try container.decodeIfPresent(Int.self, forKey: .seed),
            now: try container.decodeIfPresent(Date.self, forKey: .now),
            route: try container.decodeIfPresent(String.self, forKey: .route),
            skipOpening: try container.decodeIfPresent(Bool.self, forKey: .skipOpening) ?? false,
            reduceMotion: try container.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false,
            textSize: try container.decodeIfPresent(String.self, forKey: .textSize),
            audioGain: try container.decodeIfPresent(Double.self, forKey: .audioGain) ?? Self.defaultAudioGain
        )
    }

    /// Parses launch JSON. Returns nil for a missing or empty value, and throws for malformed JSON.
    static func parse(_ json: String?) throws -> AgentLaunchConfig? {
        guard let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AgentLaunchConfig.self, from: Data(json.utf8))
    }
}
#endif
