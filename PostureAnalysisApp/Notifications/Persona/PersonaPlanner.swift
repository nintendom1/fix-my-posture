import Foundation
import StoryProgress

/// The single pure decision function for Extra Personable. Given a context it returns what to do now and
/// which persona notifications to schedule for the coming days, plus a trace for every candidate considered.
enum PersonaPlanner {
    /// After a story workout only the adaptive prompts that point to a next step still speak; the rest would repeat
    /// the scene.
    private static let storyWorkoutContentKeys: Set<String> = [
        "adaptive.progressed", "adaptive.regressed", "adaptive.bonusOffered",
    ]

    typealias Detect = (_ context: PersonaContext, _ asOf: Date, _ projected: Bool) -> [PersonaObservation]
    typealias Compose = (_ catalog: PersonaContentCatalog, _ contentKey: String, _ tone: PersonaTone,
                         _ familiarity: PersonaFamiliarity, _ values: [String: String], _ variant: Int,
                         _ intro: Bool, _ stage: StoryVoiceStage?, _ remembered: Bool) -> PersonaComposition?

    /// The shared copy composer as a `Compose`.
    static let standardCompose: Compose = { catalog, key, tone, familiarity, values, variant, intro, stage, remembered in
        PersonaCopyComposer.compose(
            catalog: catalog, contentKey: key, tone: tone, familiarity: familiarity, values: values,
            variant: variant, intro: intro, stage: stage, remembered: remembered
        )
    }

    /// Uses the registered detectors and the shared copy composer unless a caller supplies a detector.
    static func plan(
        context: PersonaContext,
        quietHours: any QuietHoursProviding,
        catalog: PersonaContentCatalog,
        policy: PersonaPolicy = .standard,
        detect: Detect? = nil,
        voice: NotificationVoiceProvider? = nil,
        storyWorkout: Bool = false
    ) -> PersonaPlan {
        let detector = detect ?? { context, asOf, projected in
            PersonaDetectors.observations(context, asOf: asOf, projected: projected, policy: policy)
        }
        return plan(
            context: context,
            quietHours: quietHours,
            catalog: catalog,
            policy: policy,
            detect: detector,
            compose: standardCompose,
            voice: voice,
            storyWorkout: storyWorkout
        )
    }

    /// Composition seam for deterministic planner tests and alternate internal composition behavior.
    static func plan(
        context: PersonaContext,
        quietHours: any QuietHoursProviding,
        catalog: PersonaContentCatalog,
        policy: PersonaPolicy = .standard,
        detect: Detect,
        compose: @escaping Compose = PersonaPlanner.standardCompose,
        voice: NotificationVoiceProvider? = nil,
        storyWorkout: Bool = false
    ) -> PersonaPlan {
        guard context.isActive else { return .empty }

        let now = context.now
        let calendar = context.calendar
        let fired = context.traceState.fired(asOf: now)
        let committed = context.traceState.committed(asOf: now)
        var state = PlanningState(
            usedKeys: Set(committed.map { $0.observation.key.string }),
            similarDates: similarDates(committed: committed),
            standaloneByDay: standaloneCounts(committed: committed, calendar: calendar),
            recentTones: context.traceState.recentTones(asOf: now, limit: policy.recentToneLimit),
            introAvailable: context.isIntro,
            dailyCap: policy.dailyStandaloneCap,
            cooling: PersonaCooling.level(
                engagement: context.traceState.engagement,
                sent: fired,
                now: now,
                policy: policy
            )
        )
        let decisionID = UUID()

        if context.trigger.shouldEvaluateImmediately {
            evaluate(
                detect(context, now, false),
                slot: now,
                isImmediate: true,
                recordSuppressed: true,
                decisionID: decisionID,
                context: context,
                quietHours: quietHours,
                catalog: catalog,
                policy: policy,
                compose: compose,
                voice: voice,
                storyWorkout: storyWorkout,
                state: &state
            )
        }

        let today = calendar.startOfDay(for: now)
        // Keep today's already-planned fallback time instead of pushing it back an hour on every app activation.
        let pendingTodaySlot = context.traceState.sent
            .filter { $0.isProjected && $0.isPending(asOf: now) }
            .compactMap(\.fireDate)
            .filter { calendar.isDate($0, inSameDayAs: now) }
            .min()
        for offset in 0...max(0, policy.projectionHorizonDays) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let slot = projectedSlot(
                    on: day,
                    offset: offset,
                    now: now,
                    pendingTodaySlot: pendingTodaySlot,
                    reminderSlots: context.reminderSlotTimes,
                    calendar: calendar,
                    policy: policy
                  ) else { continue }

            if quietHours.quietInterval(containing: slot, calendar: calendar) != nil { continue }
            // The player said "Not today": nothing more from her that day.
            if voice?(slot).isNotTodayDay == true { continue }

            let dayKey = calendar.startOfDay(for: day)
            if state.standaloneByDay[dayKey, default: 0] >= policy.dailyStandaloneCap { continue }
            guard policy.projectedPerDay > 0 else { continue }

            evaluate(
                detect(context, slot, true),
                slot: slot,
                isImmediate: false,
                recordSuppressed: offset == 0,
                decisionID: decisionID,
                context: context,
                quietHours: quietHours,
                catalog: catalog,
                policy: policy,
                compose: compose,
                voice: voice,
                storyWorkout: storyWorkout,
                state: &state
            )
        }

        let scheduled = state.scheduled.sorted { lhs, rhs in
            let leftDate = fireDate(for: lhs.trigger, calendar: calendar, relativeTo: now)
            let rightDate = fireDate(for: rhs.trigger, calendar: calendar, relativeTo: now)
            if leftDate != rightDate { return leftDate < rightDate }
            return lhs.identifier < rhs.identifier
        }
        return PersonaPlan(
            immediate: state.immediate, scheduled: scheduled, traces: state.traces, adaptiveFold: state.adaptiveFold
        )
    }

    private struct PlanningState {
        var traces: [PersonaDecisionTrace] = []
        var scheduled: [PersonaNotificationRequest] = []
        var immediate: PersonaImmediate?
        var adaptiveFold: PersonaFoldMetadata?
        var usedKeys: Set<String>
        /// Fire dates of committed messages and of this plan's winners, by `family.kind`, for the similar rule.
        var similarDates: [String: [Date]]
        /// Keys won earlier in this plan, so the same observation from a later pass is not logged as suppressed.
        var wonKeys: Set<String> = []
        var standaloneByDay: [Date: Int]
        var recentTones: [PersonaTone]
        var introAvailable: Bool
        let dailyCap: Int
        let cooling: PersonaCoolingLevel
    }

    private static func similarDates(committed: [PersonaDecisionTrace]) -> [String: [Date]] {
        var result: [String: [Date]] = [:]
        for trace in committed {
            guard let fireDate = trace.fireDate else { continue }
            result[trace.observation.key.familyKind, default: []].append(fireDate)
        }
        return result
    }

    private static func standaloneCounts(
        committed: [PersonaDecisionTrace],
        calendar: Calendar
    ) -> [Date: Int] {
        var result: [Date: Int] = [:]
        for trace in committed where trace.delivery.isStandalone {
            guard let fireDate = trace.fireDate else { continue }
            result[calendar.startOfDay(for: fireDate), default: 0] += 1
        }
        return result
    }

    private static func projectedSlot(
        on day: Date,
        offset: Int,
        now: Date,
        pendingTodaySlot: Date?,
        reminderSlots: [Date],
        calendar: Calendar,
        policy: PersonaPolicy
    ) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = policy.projectedHour
        components.minute = policy.projectedMinute
        guard var slot = calendar.date(from: components) else { return nil }

        if offset == 0 && slot <= now {
            slot = pendingTodaySlot ?? now.addingTimeInterval(TimeInterval(policy.todayFallbackDelayMinutes) * 60)
            guard calendar.isDate(slot, inSameDayAs: day) else { return nil }
        }

        let minimumDistance = TimeInterval(policy.minimumMinutesFromReminderSlot) * 60
        let orderedReminders = reminderSlots.sorted()
        for _ in 0..<2 {
            guard let collision = orderedReminders.first(where: {
                calendar.isDate($0, inSameDayAs: day) && abs($0.timeIntervalSince(slot)) < minimumDistance
            }) else { break }
            slot = collision.addingTimeInterval(minimumDistance)
        }
        return calendar.isDate(slot, inSameDayAs: day) ? slot : nil
    }

    private static func evaluate(
        _ candidates: [PersonaObservation],
        slot: Date,
        isImmediate: Bool,
        recordSuppressed: Bool,
        decisionID: UUID,
        context: PersonaContext,
        quietHours: any QuietHoursProviding,
        catalog: PersonaContentCatalog,
        policy: PersonaPolicy,
        compose: Compose,
        voice: NotificationVoiceProvider?,
        storyWorkout: Bool,
        state: inout PlanningState
    ) {
        let calendar = context.calendar
        let slotDay = calendar.startOfDay(for: slot)
        let standaloneCountToday = state.standaloneByDay[slotDay, default: 0]
        // A story workout is answered in the scene; only a next-step adaptive prompt still goes out, in the app's plain
        // voice. It stands in for a line folded into the acknowledgment, so the standalone limits (similar messages,
        // cooling, low salience, daily cap) do not drop it. Silent observations are dropped here so they never outrank
        // one that can speak.
        let plainOnly = storyWorkout && isImmediate
        let slotStage = plainOnly ? .neutral : voice?(slot).stage
        var speakable: [PersonaObservation] = []
        for candidate in candidates {
            let skip: PersonaStorySkip?
            if plainOnly && !storyWorkoutContentKeys.contains(candidate.contentKey) {
                skip = .storyWorkout
            } else if let slotStage, catalog.isSilent(candidate.contentKey, in: slotStage) {
                skip = .silentBeforeMeeting
            } else {
                skip = nil
            }
            guard let skip else {
                speakable.append(candidate)
                continue
            }
            let count = state.traces.count
            appendSuppressed(
                candidate, salience: candidate.salience, reason: .noContent, delivery: .none,
                tone: nil, recentSimilarCount: 0, standaloneCountToday: standaloneCountToday,
                quietDeferred: false, decisionID: decisionID, context: context,
                recordSuppressed: recordSuppressed, state: &state, why: skip.description
            )
            if state.traces.count > count { state.traces[count].storySkip = skip }
        }
        let sorted = speakable.enumerated().sorted { lhs, rhs in
            let left = lhs.element
            let right = rhs.element
            if left.salience != right.salience { return left.salience > right.salience }
            if left.family.priority != right.family.priority { return left.family.priority > right.family.priority }
            if left.evidence.strength != right.evidence.strength { return left.evidence.strength > right.evidence.strength }
            if left.key.string != right.key.string { return left.key.string < right.key.string }
            return lhs.offset < rhs.offset
        }.map { $0.element }

        for (index, candidate) in sorted.enumerated() {
            var salience = candidate.isNegative ? min(candidate.salience, .medium) : candidate.salience
            let similarCount = recentSimilarCount(for: candidate, at: slot, state: state, calendar: calendar, policy: policy)
            if candidate.isNegative && candidate.evidence.strength < policy.negativeMinimumStrength {
                appendSuppressed(
                    candidate, salience: salience, reason: .lowSalience, delivery: .none,
                    tone: nil, recentSimilarCount: similarCount, standaloneCountToday: standaloneCountToday,
                    quietDeferred: false, decisionID: decisionID, context: context,
                    recordSuppressed: recordSuppressed, state: &state
                )
                continue
            }

            if state.usedKeys.contains(candidate.key.string) {
                // Already won earlier in this plan (for example the immediate pass): nothing to report.
                if state.wonKeys.contains(candidate.key.string) { continue }
                appendSuppressed(
                    candidate, salience: salience, reason: .recentlySent, delivery: .none,
                    tone: nil, recentSimilarCount: similarCount, standaloneCountToday: standaloneCountToday,
                    quietDeferred: false, decisionID: decisionID, context: context,
                    recordSuppressed: recordSuppressed, state: &state
                )
                continue
            }

            let similarLowered = !plainOnly && similarCount >= policy.similarDowngradeCount
            let wasLoweredBySimilarRule = similarLowered && salience > .low
            if similarLowered { salience = salience.lowered }

            let cooling = plainOnly ? .none : state.cooling
            guard let adjusted = PersonaCooling.adjusted(salience, for: candidate, level: cooling) else {
                appendSuppressed(
                    candidate, salience: salience, reason: .cooling, delivery: .none,
                    tone: nil, recentSimilarCount: similarCount, standaloneCountToday: standaloneCountToday,
                    quietDeferred: false, decisionID: decisionID, context: context,
                    recordSuppressed: recordSuppressed, state: &state
                )
                continue
            }
            salience = adjusted

            let delivery: PersonaDelivery
            if isImmediate && context.acknowledgmentWillFire {
                delivery = salience == .low ? .foldedAppend : .foldedReplace
            } else {
                switch salience {
                case .high: delivery = .active
                case .medium: delivery = .passive
                case .low where plainOnly: delivery = .passive
                case .low:
                    let reason: PersonaSuppressionReason = wasLoweredBySimilarRule ? .similarDowngrade : .lowSalience
                    appendSuppressed(
                        candidate, salience: salience, reason: reason, delivery: .inAppOnly,
                        tone: nil, recentSimilarCount: similarCount, standaloneCountToday: standaloneCountToday,
                        quietDeferred: false, decisionID: decisionID, context: context,
                        recordSuppressed: recordSuppressed, state: &state
                    )
                    if isImmediate { state.immediate = .inAppOnly }
                    continue
                }
            }

            let fireDateAndTrigger = plannedFire(
                delivery: delivery,
                slot: slot,
                isImmediate: isImmediate,
                context: context,
                quietHours: quietHours,
                policy: policy
            )
            let fireDate = fireDateAndTrigger.fireDate
            let quietDeferred = fireDateAndTrigger.quietDeferred
            if delivery.isStandalone && !plainOnly {
                let fireDay = calendar.startOfDay(for: fireDate)
                let alreadyPlanned = state.standaloneByDay[fireDay, default: 0]
                if alreadyPlanned >= policy.dailyStandaloneCap {
                    appendSuppressed(
                        candidate, salience: salience, reason: .dailyCapReached, delivery: delivery,
                        tone: nil, recentSimilarCount: similarCount, standaloneCountToday: standaloneCountToday,
                        quietDeferred: quietDeferred, decisionID: decisionID, context: context,
                        recordSuppressed: recordSuppressed, state: &state,
                        why: suppressionExplanation(.dailyCapReached, count: alreadyPlanned, cap: policy.dailyStandaloneCap)
                    )
                    continue
                }
            }

            let snapshot = plainOnly ? .neutral : voice?(fireDate)
            let familiarity = snapshot.map {
                NotificationVoiceRules.familiarity(context.familiarity, cappedFor: $0.stage)
            } ?? context.familiarity
            let tone = PersonaToneSelector.tone(
                for: candidate,
                familiarity: familiarity,
                trajectory: context.trajectory,
                recentTones: state.recentTones,
                policy: policy,
                allowed: snapshot.map { NotificationVoiceRules.allowedTones(in: $0.stage) }
            )
            let variant = NotificationCopyPicker.variant(
                scenarioID: candidate.key.string,
                dayNumber: NotificationCopyPicker.dayNumber(for: fireDate, calendar: calendar),
                slotIndex: 0
            )
            guard let composition = compose(
                catalog, candidate.contentKey, tone, familiarity,
                candidate.values, variant, state.introAvailable, snapshot?.stage,
                snapshot?.remembers(factStartedAt: candidate.factStartedAt, calendar: calendar) ?? true
            ) else {
                appendSuppressed(
                    candidate, salience: salience, reason: .noContent, delivery: delivery,
                    tone: tone, recentSimilarCount: similarCount, standaloneCountToday: standaloneCountToday,
                    quietDeferred: quietDeferred, decisionID: decisionID, context: context,
                    recordSuppressed: recordSuppressed, state: &state
                )
                continue
            }

            let winnerTraceID = UUID()
            var identifier: String?
            switch delivery {
            case .foldedReplace:
                state.immediate = .fold(.replace(composition.content))
                state.adaptiveFold = adaptiveFold(for: candidate, traceID: winnerTraceID)
            case .foldedAppend:
                state.immediate = .fold(.append(line: composition.content.body))
                state.adaptiveFold = adaptiveFold(for: candidate, traceID: winnerTraceID)
            case .active, .passive:
                let dateComponents = calendar.dateComponents([.year, .month, .day], from: fireDate)
                let projected = !isImmediate
                let requestID = PersonaNotificationRequest.identifier(
                    day: dateComponents,
                    observationKey: candidate.key.string,
                    projected: projected
                )
                identifier = requestID
                let request = makeRequest(
                    identifier: requestID,
                    observation: candidate,
                    composition: composition,
                    delivery: delivery,
                    trigger: fireDateAndTrigger.trigger,
                    traceID: winnerTraceID
                )
                if isImmediate {
                    state.immediate = .standalone(request)
                } else {
                    state.scheduled.append(request)
                }
            case .inAppOnly, .none:
                continue
            }

            let fireDay = calendar.startOfDay(for: fireDate)
            let standaloneCountOnFireDay = state.standaloneByDay[fireDay, default: 0]
            if delivery.isStandalone { state.standaloneByDay[fireDay, default: 0] += 1 }
            state.usedKeys.insert(candidate.key.string)
            state.wonKeys.insert(candidate.key.string)
            state.similarDates[candidate.key.familyKind, default: []].append(fireDate)
            state.recentTones.insert(tone, at: 0)
            state.recentTones = Array(state.recentTones.prefix(max(0, policy.recentToneLimit)))
            if !composition.introDropped { state.introAvailable = false }

            let why = winnerExplanation(
                observation: candidate,
                salience: salience,
                otherCandidateCount: max(0, sorted.count - 1),
                standaloneCountToday: standaloneCountOnFireDay,
                cap: policy.dailyStandaloneCap,
                tone: tone,
                familiarity: familiarity
            )
            state.traces.append(PersonaDecisionTrace(
                id: winnerTraceID,
                decisionID: decisionID,
                decidedAt: context.now,
                observation: candidate,
                salience: salience,
                delivery: delivery,
                tone: tone,
                familiarity: familiarity,
                trajectory: context.trajectory,
                templateID: composition.templateID,
                title: composition.content.title,
                body: composition.content.body,
                standaloneCountToday: standaloneCountOnFireDay,
                quietDeferred: quietDeferred,
                cooling: state.cooling,
                recentSimilarCount: similarCount,
                whyThisWon: why,
                outcome: .sent(fireDate: fireDate, identifier: identifier),
                stage: snapshot?.stage,
                leftIntroUnused: composition.introDropped ? true : nil
            ))

            for lowerCandidate in sorted.dropFirst(index + 1) {
                let lowerSalience = lowerCandidate.isNegative ? min(lowerCandidate.salience, .medium) : lowerCandidate.salience
                let lowerSimilarCount = recentSimilarCount(
                    for: lowerCandidate,
                    at: slot,
                    state: state,
                    calendar: calendar,
                    policy: policy
                )
                appendSuppressed(
                    lowerCandidate,
                    salience: lowerSalience,
                    reason: .lowerPriorityThanSelected,
                    delivery: .none,
                    tone: nil,
                    recentSimilarCount: lowerSimilarCount,
                    standaloneCountToday: standaloneCountToday,
                    quietDeferred: false,
                    decisionID: decisionID,
                    context: context,
                    recordSuppressed: recordSuppressed,
                    state: &state,
                    why: "Lower priority than \(candidate.contentKey)."
                )
            }
            return
        }
    }

    /// Messages of the same `family.kind` in the similar window ending at `date`: committed ones (fired, pending
    /// immediate, folds) plus winners earlier in this plan, so one reconcile cannot schedule a week of the same nudge.
    private static func recentSimilarCount(
        for candidate: PersonaObservation,
        at date: Date,
        state: PlanningState,
        calendar: Calendar,
        policy: PersonaPolicy
    ) -> Int {
        let cutoff = calendar.date(byAdding: .day, value: -max(0, policy.similarWindowDays), to: date) ?? date
        return state.similarDates[candidate.key.familyKind, default: []]
            .filter { $0 >= cutoff && $0 <= date }
            .count
    }

    private static func plannedFire(
        delivery: PersonaDelivery,
        slot: Date,
        isImmediate: Bool,
        context: PersonaContext,
        quietHours: any QuietHoursProviding,
        policy: PersonaPolicy
    ) -> (fireDate: Date, trigger: PersonaNotificationRequest.Trigger, quietDeferred: Bool) {
        let calendar = context.calendar
        if delivery.isStandalone && isImmediate,
           !context.appIsActive,
           let interval = quietHours.quietInterval(containing: context.now, calendar: calendar) {
            return (interval.end, .at(dateComponents(for: interval.end, calendar: calendar)), true)
        }
        if isImmediate {
            let date = context.now.addingTimeInterval(TimeInterval(policy.immediateDelaySeconds))
            return (date, .after(seconds: policy.immediateDelaySeconds), false)
        }
        return (slot, .at(dateComponents(for: slot, calendar: calendar)), false)
    }

    private static func dateComponents(for date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    private static func makeRequest(
        identifier: String,
        observation: PersonaObservation,
        composition: PersonaComposition,
        delivery: PersonaDelivery,
        trigger: PersonaNotificationRequest.Trigger,
        traceID: UUID
    ) -> PersonaNotificationRequest {
        let isAdaptive = PersonaNotificationRequest.isAdaptive(observationKey: observation.key.string)
        var userInfo = PersonaNotificationRequest.traceUserInfo(traceID: traceID, observationKey: observation.key.string)
        if !isAdaptive, let suggestion = observation.suggestion {
            let target: WorkoutReminderTarget
            switch suggestion {
            case .routine(let id, _): target = .routine(id)
            case .exercise(let id, _): target = .exercise(id)
            }
            userInfo.merge(target.payload) { _, new in new }
        }
        return PersonaNotificationRequest(
            identifier: identifier,
            title: composition.content.title,
            body: composition.content.body,
            imageAssetName: composition.content.artAssetName,
            categoryIdentifier: isAdaptive ? NotificationCategory.adaptive : NotificationCategory.persona,
            interruption: delivery == .active ? .active : .passive,
            trigger: trigger,
            userInfo: userInfo
        )
    }

    private static func adaptiveFold(for observation: PersonaObservation, traceID: UUID) -> PersonaFoldMetadata? {
        let key = observation.key.string
        guard PersonaNotificationRequest.isAdaptive(observationKey: key) else { return nil }
        return PersonaFoldMetadata(
            categoryIdentifier: NotificationCategory.adaptive,
            userInfo: PersonaNotificationRequest.traceUserInfo(traceID: traceID, observationKey: key)
        )
    }

    private static func appendSuppressed(
        _ observation: PersonaObservation,
        salience: PersonaSalience,
        reason: PersonaSuppressionReason,
        delivery: PersonaDelivery,
        tone: PersonaTone?,
        recentSimilarCount: Int,
        standaloneCountToday: Int,
        quietDeferred: Bool,
        decisionID: UUID,
        context: PersonaContext,
        recordSuppressed: Bool,
        state: inout PlanningState,
        why: String? = nil
    ) {
        guard recordSuppressed else { return }
        state.traces.append(PersonaDecisionTrace(
            id: UUID(),
            decisionID: decisionID,
            decidedAt: context.now,
            observation: observation,
            salience: salience,
            delivery: delivery,
            tone: tone,
            familiarity: context.familiarity,
            trajectory: context.trajectory,
            templateID: nil,
            title: nil,
            body: nil,
            standaloneCountToday: standaloneCountToday,
            quietDeferred: quietDeferred,
            cooling: state.cooling,
            recentSimilarCount: recentSimilarCount,
            whyThisWon: why ?? suppressionExplanation(reason, count: standaloneCountToday, cap: state.dailyCap),
            outcome: .suppressed(reason)
        ))
    }

    private static func suppressionExplanation(
        _ reason: PersonaSuppressionReason,
        count: Int,
        cap: Int
    ) -> String {
        switch reason {
        case .disabled: "Suppressed: Extra Personable is disabled."
        case .recentlySent: "Suppressed: this observation was recently sent."
        case .similarDowngrade: "Suppressed: similar observations lowered salience below the delivery bar."
        case .cooling: "Suppressed: cooling removed this observation."
        case .dailyCapReached: "Suppressed: daily cap reached (\(count)/\(cap))."
        case .quietHours: "Suppressed: the slot falls in quiet hours."
        case .lowSalience: "Suppressed: low salience has no acknowledgment to ride on."
        case .noContent: "Suppressed: no eligible content was available."
        case .lowerPriorityThanSelected: "Suppressed: a higher-priority observation was selected."
        }
    }

    private static func winnerExplanation(
        observation: PersonaObservation,
        salience: PersonaSalience,
        otherCandidateCount: Int,
        standaloneCountToday: Int,
        cap: Int,
        tone: PersonaTone,
        familiarity: PersonaFamiliarity
    ) -> String {
        let candidateWord = otherCandidateCount == 1 ? "candidate" : "candidates"
        return "\(salience.rawValue.uppercased()) \(observation.contentKey) beat \(otherCandidateCount) other \(candidateWord); \(standaloneCountToday)/\(cap) standalone that day; tone \(tone.rawValue) at \(familiarity.rawValue)."
    }

    private static func fireDate(
        for trigger: PersonaNotificationRequest.Trigger,
        calendar: Calendar,
        relativeTo now: Date
    ) -> Date {
        switch trigger {
        case .after(let seconds): now.addingTimeInterval(TimeInterval(seconds))
        case .at(let components): calendar.date(from: components) ?? .distantFuture
        }
    }
}
