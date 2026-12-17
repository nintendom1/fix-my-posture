import Foundation
import StoryProgress

enum NotificationScenarioCatalogError: Error, LocalizedError, Equatable {
    case missingDataAsset
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .missingDataAsset:
            "The notification scenario data is missing from the app."
        case .invalid(let reason):
            "The notification scenario data is invalid: \(reason)"
        }
    }
}

/// The notification scenarios the app ships with, loaded from the `NotificationScenarios` data set.
struct NotificationScenarioCatalog: Equatable {
    static let dataAssetName = "NotificationScenarios"

    let sampleSuggestion: String
    let scenarios: [NotificationScenario]

    private struct Document: Decodable {
        let version: Int
        let sampleSuggestion: String
        let scenarios: [NotificationScenario]
    }

    init(data: Data) throws {
        let document: Document
        do {
            document = try JSONDecoder().decode(Document.self, from: data)
        } catch {
            throw NotificationScenarioCatalogError.invalid(error.localizedDescription)
        }
        guard document.version == 1 else {
            throw NotificationScenarioCatalogError.invalid("unsupported version \(document.version)")
        }
        var seen = Set<String>()
        for scenario in document.scenarios {
            guard seen.insert(scenario.id).inserted else {
                throw NotificationScenarioCatalogError.invalid("duplicate scenario \(scenario.id)")
            }
            guard !scenario.art.isEmpty, !scenario.copy.isEmpty else {
                throw NotificationScenarioCatalogError.invalid("scenario \(scenario.id) has no art or copy")
            }
            try Self.checkVoices(scenario)
        }
        sampleSuggestion = document.sampleSuggestion
        scenarios = document.scenarios
    }

    /// Every stage needs a title and a body, including when the facts are older than her memory.
    private static func checkVoices(_ scenario: NotificationScenario) throws {
        guard scenario.title.isWellFormed, scenario.copy.allSatisfy(\.isWellFormed) else {
            throw NotificationScenarioCatalogError.invalid("scenario \(scenario.id) has a malformed line")
        }
        for stage in StoryVoiceStage.allCases {
            guard scenario.title.text(in: stage, remembered: false) != nil,
                  scenario.copy.contains(where: { $0.text(in: stage, remembered: false) != nil }) else {
                throw NotificationScenarioCatalogError.invalid(
                    "scenario \(scenario.id) has nothing to say in \(stage.rawValue)"
                )
            }
        }
    }

    func scenario(id: String) -> NotificationScenario? {
        scenarios.first { $0.id == id }
    }

    func scenarios(of kind: NotificationScenario.Kind) -> [NotificationScenario] {
        scenarios.filter { $0.kind == kind }
    }
}
