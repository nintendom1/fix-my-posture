import Foundation
import StoryProgress
import XCTest
@testable import PostureAnalysisApp

/// Notifications in the story's four voice stages: copy, memory tags, art, and what the planners do with them.
final class NotificationVoiceTests: XCTestCase {
    private let calendar = FixedClock.calendar
    private let stages = StoryVoiceStage.allCases

    private func scenarios() throws -> NotificationScenarioCatalog {
        try NotificationScenarioCatalog.bundled(bundle: Bundle(for: AppEnvironment.self))
    }

    private func personas() throws -> PersonaContentCatalog {
        try PersonaContentCatalog.bundled(bundle: Bundle(for: AppEnvironment.self))
    }

    // MARK: Copy

    func testALineDecodesAPlainStringAndStageWordings() throws {
        let plain = try decode(#""Hello""#)
        for stage in stages {
            XCTAssertEqual(plain.text(in: stage, remembered: false)?.text, "Hello")
            XCTAssertEqual(plain.text(in: stage, remembered: false)?.tag, NotificationMemoryTag.none)
        }

        let tagged = try decode(#"{"neutral":"N","thisWeek":{"week":"W","reported":"R"},"stranger":{"week":"only"}}"#)
        XCTAssertEqual(tagged.text(in: .thisWeek, remembered: true)?.text, "W")
        XCTAssertEqual(tagged.text(in: .thisWeek, remembered: false)?.text, "R")
        XCTAssertNil(tagged.text(in: .stranger, remembered: false), "a lone week line is skipped for older facts")
        XCTAssertNil(tagged.text(in: .forgotten, remembered: true))
        XCTAssertThrowsError(try decode(#"{"someday":"x"}"#))
        XCTAssertThrowsError(try decode(#"{"stranger":{"sometime":"x"}}"#))
        XCTAssertFalse(try decode(#"{"neutral":{"week":"x"}}"#).isWellFormed)
    }

    func testEveryStageHasCopyForEveryScenarioAndVariant() throws {
        let catalog = try scenarios()
        for scenario in catalog.scenarios {
            let values = scenario.sampleValues(suggestion: catalog.sampleSuggestion)
            for stage in stages {
                for remembered in [true, false] {
                    for variant in 0..<scenario.copy.count {
                        let content = NotificationContentBuilder.make(
                            scenario: scenario, variant: variant, values: values, stage: stage, remembered: remembered
                        )
                        XCTAssertNotNil(content, "\(scenario.id) \(stage) \(variant)")
                        XCTAssertNotEqual(content?.title, NotificationContentBuilder.fallbackTitle, scenario.id)
                        XCTAssertFalse(content?.body.contains("{") ?? true, "\(scenario.id) left a placeholder")
                    }
                }
            }
        }
    }

    func testEveryStageHasPersonaCopyExceptSilentBanterInNeutral() throws {
        let catalog = try personas()
        for key in catalog.contentKeys {
            let entry = try XCTUnwrap(catalog.entry(key))
            for stage in stages {
                let composition = PersonaCopyComposer.compose(
                    catalog: catalog, contentKey: key, tone: entry.defaultTone, familiarity: .new,
                    values: entry.sample, variant: 0, intro: false, stage: stage, remembered: false
                )
                if stage == .neutral && PersonaContentCatalog.silentInNeutral.contains(key) {
                    XCTAssertNil(composition, "\(key) is banter for someone she has met")
                    XCTAssertTrue(catalog.isSilent(key, in: stage))
                } else {
                    XCTAssertNotNil(composition, "\(key) \(stage)")
                    XCTAssertFalse(catalog.isSilent(key, in: stage))
                }
            }
        }
        XCTAssertEqual(PersonaContentCatalog.silentInNeutral.count, 10)
    }

    func testNeutralHasNoArtAndNeverSpeaksAsHer() throws {
        let catalog = try scenarios()
        for scenario in catalog.scenarios {
            let values = scenario.sampleValues(suggestion: "Rows · 3 × 8")
            for variant in 0..<scenario.copy.count {
                let content = try XCTUnwrap(NotificationContentBuilder.make(
                    scenario: scenario, variant: variant, values: values, stage: .neutral, remembered: false
                ))
                XCTAssertNil(content.artAssetName, scenario.id)
                assertNotFirstPerson(content.title, scenario.id)
                assertNotFirstPerson(content.body, scenario.id)
            }
        }

        let persona = try personas()
        for key in persona.contentKeys {
            let entry = try XCTUnwrap(persona.entry(key))
            for tone in PersonaTone.allCases {
                for variant in 0..<12 {
                    guard let content = PersonaCopyComposer.compose(
                        catalog: persona, contentKey: key, tone: tone, familiarity: .longTerm, values: entry.sample,
                        variant: variant, intro: true, stage: .neutral
                    )?.content else { continue }
                    XCTAssertNil(content.artAssetName, key)
                    assertNotFirstPerson(content.title, key)
                    assertNotFirstPerson(content.body, key)
                }
            }
        }
    }

    func testNoStagePicksAWeekLineForFactsOutsideHerMemory() throws {
        let catalog = try scenarios()
        for scenario in catalog.scenarios {
            let values = scenario.sampleValues(suggestion: catalog.sampleSuggestion)
            for stage in stages {
                for variant in 0..<scenario.copy.count {
                    let voiced = try XCTUnwrap(NotificationContentBuilder.voiced(
                        scenario: scenario, variant: variant, values: values, stage: stage, remembered: false
                    ))
                    XCTAssertNotEqual(voiced.tag, .week, "\(scenario.id) \(stage) \(voiced.content.body)")
                }
            }
        }

        let persona = try personas()
        for key in persona.contentKeys {
            let entry = try XCTUnwrap(persona.entry(key))
            for stage in stages {
                for variant in 0..<12 {
                    let composition = PersonaCopyComposer.compose(
                        catalog: persona, contentKey: key, tone: entry.defaultTone, familiarity: .familiar,
                        values: entry.sample, variant: variant, intro: false, stage: stage, remembered: false
                    )
                    XCTAssertNotEqual(composition?.tag, .week, "\(key) \(stage)")
                }
            }
        }
    }

    func testAReportedBodyKeepsAReportedTitle() throws {
        let scenario = try XCTUnwrap(scenarios().scenario(id: "early-streak-forming"))
        let values: NotificationValues = [.streak: "3"]

        let old = try XCTUnwrap(NotificationContentBuilder.make(
            scenario: scenario, variant: 0, values: values, stage: .stranger, remembered: false
        ))
        XCTAssertEqual(old.title, "Log: 3 days")
        XCTAssertEqual(old.body, "Your log says a streak is going. Nice!")

        let seen = try XCTUnwrap(NotificationContentBuilder.make(
            scenario: scenario, variant: 0, values: values, stage: .stranger, remembered: true
        ))
        XCTAssertEqual(seen.title, "3-day streak")
        XCTAssertEqual(seen.body, "We’re getting a streak going.")
    }

    func testAScheduleThatIsNotDailyDoesNotCallSevenInARowAWeek() throws {
        let scenario = try XCTUnwrap(scenarios().scenario(id: "one-week-milestone"))
        func title(daily: Bool) -> String? {
            NotificationContentBuilder.make(
                scenario: scenario, variant: 0, values: [:], stage: .thisWeek, isDailySchedule: daily
            )?.title
        }
        XCTAssertEqual(title(daily: true), "A whole week")
        XCTAssertEqual(title(daily: false), "Seven in a row")
        XCTAssertTrue(NotificationPlanner.isDaily(settings()))
        XCTAssertFalse(NotificationPlanner.isDaily(settings(recurrence: .everyOtherDay)))
        XCTAssertTrue(NotificationPlanner.isDaily(settings(recurrence: .weekly, weekdays: Set(1...7))))
    }

    // MARK: Persona rules

    func testStagesLimitTonesFamiliarityAndFragments() throws {
        XCTAssertFalse(NotificationVoiceRules.allowedTones(in: .stranger).contains(.proud))
        XCTAssertTrue(NotificationVoiceRules.allowedTones(in: .thisWeek).contains(.proud))
        for stage in stages {
            let tones = NotificationVoiceRules.allowedTones(in: stage)
            XCTAssertTrue(tones.isDisjoint(with: [.smug, .competitive, .annoyed, .disappointed]), "\(stage)")
        }
        XCTAssertEqual(NotificationVoiceRules.familiarity(.longTerm, cappedFor: .forgotten), .new)
        XCTAssertEqual(NotificationVoiceRules.familiarity(.longTerm, cappedFor: .thisWeek), .familiar)

        let persona = try personas()
        let entry = try XCTUnwrap(persona.entry("achievement.pr.weight"))
        for stage in stages {
            for variant in 0..<24 {
                let composition = try XCTUnwrap(PersonaCopyComposer.compose(
                    catalog: persona, contentKey: entry.key, tone: .smug, familiarity: .longTerm,
                    values: entry.sample, variant: variant, intro: true, stage: stage, remembered: true
                ))
                XCTAssertEqual(composition.introDropped, stage != .thisWeek, "\(stage) \(composition.content.body)")
                XCTAssertFalse(composition.content.body.contains("show-off"), "smug is gated in \(stage)")
            }
        }
    }

    // MARK: Planning

    func testADeliveryAfterTheWeekEndsIsWrittenAsForgotten() throws {
        let weekEnd = date(19, hour: 0)
        let planned = try plan(records: [record(14), record(15), record(16)], now: date(17, hour: 9)) { date in
            date < weekEnd ? FakeStoryVoice.snapshot(.thisWeek) : FakeStoryVoice.snapshot(.forgotten, from: nil, to: nil)
        }
        let before = planned.filter { calendar.date(from: $0.fireDate)! < weekEnd }
        let after = planned.filter { calendar.date(from: $0.fireDate)! >= weekEnd }
        XCTAssertFalse(before.isEmpty)
        XCTAssertFalse(after.isEmpty)
        XCTAssertTrue(before.allSatisfy { $0.stage == .thisWeek })
        XCTAssertTrue(after.allSatisfy { $0.stage == .forgotten })
    }

    func testStreakFactsFromBeforeTheWindowSayWhereTheyCameFrom() throws {
        let records = [record(14), record(15), record(16)]
        let now = date(17, hour: 9)
        func first(windowStart: String?) throws -> PlannedNotification {
            try XCTUnwrap(plan(records: records, now: now) { _ in
                FakeStoryVoice.snapshot(.stranger, from: windowStart)
            }.first)
        }

        XCTAssertEqual(try first(windowStart: "2026-10-14").content.title, "3-day streak")
        XCTAssertEqual(try first(windowStart: "2026-10-15").content.title, "Log: 3 days")
        // A clock set back leaves no window, so everything is reported.
        XCTAssertEqual(try first(windowStart: nil).content.title, "Log: 3 days")
    }

    func testNotTodayDropsTheDaysRemainingSlots() throws {
        let records = [record(14), record(15), record(16)]
        let now = date(17, hour: 9)
        let planned = try plan(records: records, now: now) { date in
            FakeStoryVoice.snapshot(.thisWeek, notToday: self.calendar.isDate(date, inSameDayAs: now))
        }
        XCTAssertFalse(planned.isEmpty)
        XCTAssertFalse(planned.contains { $0.fireDate.day == 17 })
        XCTAssertTrue(planned.contains { $0.fireDate.day == 18 })
    }

    func testTheAppOnlyIntroducesItselfInNeutralWithoutHistory() throws {
        let neutral: NotificationVoiceProvider = { _ in .neutral }
        XCTAssertEqual(
            try plan(records: [], now: date(17, hour: 9), firstEver: true, voice: neutral).first?.scenarioID,
            "first-ever-notification"
        )
        XCTAssertNotEqual(
            try plan(records: [record(16)], now: date(17, hour: 9), firstEver: true, voice: neutral).first?.scenarioID,
            "first-ever-notification"
        )
    }

    func testStreakRunsRememberTheirFirstWorkout() {
        // Runs of 14-16 (three days), a miss on the 17th and 18th, then 19-20.
        let records = [record(14), record(15), record(16), record(19), record(20)]
        let summary = PlannedDaysStreak.summarize(
            records: records, settings: settings(), asOf: date(20, hour: 20), calendar: calendar
        )
        XCTAssertEqual(summary.current, 2)
        XCTAssertEqual(summary.currentRunStart, records[3].startedAt)
        XCTAssertEqual(summary.priorRunStart, records[0].startedAt)

        let broken = PlannedDaysStreak.summarize(
            records: Array(records.prefix(3)), settings: settings(), asOf: date(18, hour: 9), calendar: calendar
        )
        XCTAssertEqual(broken.brokenRunLength, 3)
        XCTAssertEqual(broken.brokenRunStart, records[0].startedAt)
        XCTAssertNil(broken.currentRunStart)
    }

    func testAnAppendedLineIsDroppedWhenItWouldCrowdTheAcknowledgment() {
        let append = { (line: String, body: String) in WorkoutReminderCoordinator.appending(line, to: body) }
        XCTAssertEqual(append("Extra.", "Done."), "Done.\nExtra.")
        XCTAssertNil(append("Extra.", "Your log says that’s seven in a row!"))
        XCTAssertNil(append(String(repeating: "x", count: 100), String(repeating: "y", count: 10)))
        XCTAssertNotNil(append(String(repeating: "x", count: 99), String(repeating: "y", count: 10)))
    }

    // MARK: Helpers

    private func decode(_ json: String) throws -> NotificationLine {
        try JSONDecoder().decode(NotificationLine.self, from: Data(json.utf8))
    }

    private func assertNotFirstPerson(
        _ text: String, _ context: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let words = text.lowercased()
            .split { !$0.isLetter && $0 != "’" && $0 != "'" }
            .map { $0.split { $0 == "’" || $0 == "'" }.first.map(String.init) ?? "" }
        XCTAssertTrue(
            Set(words).isDisjoint(with: ["i", "me", "my", "we", "us", "our"]), "\(context): \(text)",
            file: file, line: line
        )
    }

    private func plan(
        records: [WorkoutRecord], now: Date, firstEver: Bool = false, voice: @escaping NotificationVoiceProvider
    ) throws -> [PlannedNotification] {
        NotificationPlanner.plan(
            records: records, settings: settings(), now: now, calendar: calendar, suggestion: "Rows",
            isFirstEverNotification: firstEver, catalog: try scenarios(), voice: voice
        )
    }

    private func settings(
        recurrence: WorkoutReminderRecurrence = .daily, weekdays: Set<Int> = [2, 4, 6]
    ) -> WorkoutReminderSettings {
        WorkoutReminderSettings(
            enabled: true, style: .character, recurrence: recurrence, hour: 18, minute: 0,
            everyOtherDayStartDate: date(14), weekdays: weekdays
        )
    }

    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
    }

    private func record(_ day: Int) -> WorkoutRecord {
        PersonaFixtures.record(endingAt: date(day))
    }

    func testAnAppendedLineWithAButtonIsNeverDropped() {
        let long = String(repeating: "a", count: 100)
        XCTAssertNil(WorkoutReminderCoordinator.appending("One more thing.", to: long))
        XCTAssertNil(WorkoutReminderCoordinator.appending("One more thing.", to: "Your log says so."))
        XCTAssertEqual(WorkoutReminderCoordinator.appending("One more thing.", to: long, keepingButton: true),
                       long + "\nOne more thing.")
    }
}
