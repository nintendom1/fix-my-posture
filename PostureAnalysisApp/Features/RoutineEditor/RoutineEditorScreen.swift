import SwiftUI

struct RoutineEditorScreen: View {
    let state: RoutineEditorState
    let send: (RoutineEditorIntent) -> Void

    @Environment(\.playCue) private var playCue

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                navigationHeader
                nameField
                summaryCard
                exercisesHeading

                if state.items.isEmpty {
                    emptyState
                        .padding(.top, 1)
                } else {
                    VStack(spacing: 16.5) {
                        ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                            RoutineEditorItemRow(
                                item: item,
                                number: index + 1,
                                canMoveUp: index > 0,
                                canMoveDown: index < state.items.count - 1,
                                itemIDs: state.items.map(\.id),
                                send: send
                            )
                        }
                    }
                }

                addExerciseButton
                helperText

                if !state.isNew {
                    editingActions
                }

                Color.clear.frame(height: 20)
            }
            .padding(.horizontal, Metrics.Spacing.screenMargin)
            .padding(.top, 0)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .rePhaseMenuScreen()
        .sheet(isPresented: pickerBinding) {
            AddExerciseSheet(state: state, send: send)
                .presentationDetents([.height(724)])
                .presentationCornerRadius(32)
                .presentationDragIndicator(.hidden)
                .presentationBackground(RePhaseColors.porcelain)
        }
        .alert(deleteTitle, isPresented: deleteConfirmationBinding) {
            Button("Delete Routine", role: .destructive) { send(.confirmDelete) }
            Button("Cancel", role: .cancel) { send(.cancelDelete) }
        } message: {
            Text("This routine and its saved exercise order will be removed.")
        }
        .alert("Discard changes?", isPresented: discardConfirmationBinding) {
            Button("Keep Editing", role: .cancel) { send(.cancelDiscard) }
            Button("Discard", role: .destructive) { send(.confirmDiscard) }
        } message: {
            Text(state.discardMessage)
        }
    }

    private var discardConfirmationBinding: Binding<Bool> {
        Binding(get: { state.showsDiscardConfirmation }, set: { if !$0 { send(.cancelDiscard) } })
    }

    private var navigationHeader: some View {
        HStack(spacing: 0) {
            Button {
                playCue(.menuBack)
                send(.cancel)
            } label: {
                Text("Cancel")
                    .font(HomeStyle.button)
                    .foregroundStyle(palette.tabActive)
                    .fixedSize()
                    .designAnchor("editor.cancel")
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Text(state.title)
                .font(HomeStyle.serif(.headline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .designAnchor("editor.title")

            Spacer(minLength: 0)

            Button {
                playCue(.menuSelect)
                send(.save)
            } label: {
                Text("Save")
                    .font(HomeStyle.button)
                    .foregroundStyle(state.isSaveEnabled ? palette.tabActive : palette.textMuted.opacity(0.5))
                    .fixedSize()
                    .designAnchor("editor.save")
            }
            .buttonStyle(.plain)
            .disabled(!state.isSaveEnabled)
        }
        .frame(minHeight: 44)
        // Like a system navigation bar, the three labels stop growing before they crowd each other out.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Name")
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(palette.textMuted)
                .padding(.leading, 4)
                .frame(minHeight: 16, alignment: .leading)

            TextField("e.g. Morning Strength", text: nameBinding)
                .font(HomeStyle.sans(.body, weight: .medium))
                .foregroundStyle(palette.textPrimary)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(.horizontal, 16)
                .frame(minHeight: 54.5)
                .homeGlass(opacity: 0.7)
                .overlay {
                    RePhasePanelShape()
                        .stroke(palette.tabActive.opacity(0.3), lineWidth: 1.5)
                }
                .designAnchor("editor.name")
        }
    }

    private var summaryCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(state.summary)
                    .font(HomeStyle.serif(.title3, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 24, alignment: .leading)
                Text(state.timeEstimateSummary)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 15.5, alignment: .leading)
                    .designAnchor("editor.time")
            }
                .frame(maxWidth: .infinity, alignment: .leading)

            Image(material: "timer")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(palette.tabActive)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 67)
        .rePhasePanel()
        .designAnchor("editor.summary")
    }

    private var exercisesHeading: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Exercises, in order")
                .font(HomeStyle.metadata)
                .tracking(1)
                .textCase(.uppercase)
                .foregroundStyle(palette.textMuted)
            Spacer()
            HStack(spacing: 4) {
                Image(material: "drag_indicator")
                    .font(.system(size: 14))
                Text("Drag to reorder")
                    .font(HomeStyle.caption)
            }
            .foregroundStyle(palette.textSubtle)
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 16)
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Image(material: "fitness_center")
                .font(.system(size: 30, weight: .regular, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(RePhaseColors.buttonGradient, in: Circle())

            Text("Add your first exercise")
                .font(HomeStyle.sectionHeading)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, 12)

            Text("The coach runs them in this order, with rest between sets.")
                .font(HomeStyle.body)
                .foregroundStyle(palette.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 240)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 188)
        .background {
            RePhasePanelShape()
                .stroke(palette.tabActive.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
        }
        .designAnchor("editor.emptyState")
    }

    private var addExerciseButton: some View {
        Button {
            playCue(.menuSelect)
            send(.presentPicker)
        } label: {
            HStack(spacing: 6) {
                Image(material: "add")
                    .font(.system(size: 22, weight: .bold))
                Text("Add Exercise")
                    .font(HomeStyle.button)
            }
            .foregroundStyle(RePhaseColors.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RePhaseColors.startButtonGradient, in: RePhaseButtonShape())
            .contentShape(RePhaseButtonShape())
            .designAnchor("editor.addExercise")
        }
        .buttonStyle(.plain)
    }

    private var helperText: some View {
        Text("Weights are logged set by set during the workout, so you can change them as you get stronger. The same exercise can appear more than once.")
            .font(HomeStyle.caption)
            .foregroundStyle(palette.textSubtle)
            .lineSpacing(1.5)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 50.5, alignment: .topLeading)
            .designAnchor("editor.helper")
            .accessibilityLabel("Weights are logged set by set during the workout, so you can change them as you get stronger. The same exercise can appear more than once.")
    }

    private var editingActions: some View {
        HStack(spacing: 10) {
            editorAction(title: "Duplicate", icon: "content_copy", tint: palette.tabActive) {
                send(.duplicate)
            }
            .designAnchor("editor.duplicate")

            editorAction(title: "Delete Routine", icon: "delete", tint: palette.danger) {
                send(.requestDelete)
            }
            .designAnchor("editor.delete")
        }
        .padding(.top, 4)
    }

    private func editorAction(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(material: icon)
                    .font(.system(size: 20, weight: .bold))
                Text(title)
                    .font(HomeStyle.button)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 48)
            .homeGlass(opacity: 0.6)
            .contentShape(RePhasePanelShape())
        }
        .buttonStyle(.plain)
    }

    private var nameBinding: Binding<String> {
        Binding(get: { state.name }, set: { send(.nameChanged($0)) })
    }

    private var pickerBinding: Binding<Bool> {
        Binding(
            get: { state.isPickerPresented },
            set: { if !$0 { send(.dismissPicker) } }
        )
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { state.showsDeleteConfirmation },
            set: { if !$0 { send(.cancelDelete) } }
        )
    }

    private var deleteTitle: String {
        let name = state.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Delete routine?" : "Delete \u{201c}\(name)\u{201d}?"
    }
}

private struct RoutineEditorItemRow: View {
    let item: RoutineEditorItemState
    let number: Int
    let canMoveUp: Bool
    let canMoveDown: Bool
    let itemIDs: [UUID]
    let send: (RoutineEditorIntent) -> Void

    private var palette: ColorPalette { ColorTokens.palette(for: .light) }
    private var editFieldsLabel: String { item.isTimed ? "sets and hold duration" : "sets and reps" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(material: "drag_indicator")
                    .font(.system(size: 22, weight: .regular, design: .rounded))
                    .foregroundStyle(palette.textSubtle)
                    .frame(width: 22, height: 40)
                    .contentShape(Rectangle())
                    .draggable(item.id.uuidString)
                    .accessibilityLabel("Reorder \(item.name)")
                    .accessibilityHint("Drag to change the order. Move up and Move down are also available.")

                Text("\(number)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(RePhaseColors.buttonGradient, in: Circle())

                Button { send(.toggleExpanded(item.id)) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(HomeStyle.sans(.callout, weight: .medium))
                            .foregroundStyle(palette.textPrimary)
                        Text(item.targetLabel)
                            .font(HomeStyle.metadata)
                            .foregroundStyle(palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.name), \(item.targetLabel)")
                .accessibilityHint("Edit \(editFieldsLabel)")

                Button { send(.toggleExpanded(item.id)) } label: {
                    Image(material: item.isExpanded ? "expand_less" : "tune")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(palette.textSecondary)
                        .frame(width: 40, height: 40)
                        .background(RePhaseColors.memoryGlass.opacity(0.7), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.isExpanded ? "Collapse \(item.name)" : "Edit \(editFieldsLabel) for \(item.name)")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)

            if item.isExpanded {
                expandedControls
                    .padding(.horizontal, 14)
                    .padding(.bottom, 25.5)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Edit \(editFieldsLabel)")
            }
        }
        .frame(maxWidth: .infinity, minHeight: item.isExpanded ? 283.5 : 62.5, alignment: .top)
        .background(RePhasePanelShape().fill(RePhaseColors.mint.opacity(item.isExpanded ? 0.22 : 0)))
        .homeGlass(opacity: 0.6)
        .overlay {
            RePhasePanelShape()
                .stroke(palette.tabActive.opacity(item.isExpanded ? 0.5 : 0), lineWidth: 1.5)
        }
        .designAnchor(rowAnchor)
        .dropDestination(for: String.self) { values, _ in
            guard let draggedID = values.first.flatMap(UUID.init(uuidString:)),
                  let from = currentIndex(for: draggedID),
                  let to = currentIndex(for: item.id) else { return false }
            send(.move(from: from, to: to > from ? to + 1 : to))
            return true
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Move up")) { send(.moveUp(item.id)) }
        .accessibilityAction(named: Text("Move down")) { send(.moveDown(item.id)) }
    }

    private var expandedControls: some View {
        VStack(spacing: 0) {
            stepperRow("Sets", value: item.setCount, lowerBound: 1, upperBound: 10) { delta in
                send(.setCountChanged(itemID: item.id, value: item.setCount + delta))
            }
            stepperRow(item.isTimed ? "Shortest hold (s)" : "Fewest reps", value: item.minimumReps, lowerBound: 1, upperBound: 50) { delta in
                send(.minimumRepsChanged(itemID: item.id, value: item.minimumReps + delta))
            }
            stepperRow(item.isTimed ? "Longest hold (s)" : "Most reps", value: item.maximumReps, lowerBound: 1, upperBound: 50) { delta in
                send(.maximumRepsChanged(itemID: item.id, value: item.maximumReps + delta))
            }

            HStack(spacing: 8) {
                moveButton(title: "Move up", icon: "arrow_upward", enabled: canMoveUp) {
                    send(.moveUp(item.id))
                }
                moveButton(title: "Move down", icon: "arrow_downward", enabled: canMoveDown) {
                    send(.moveDown(item.id))
                }
                Button { send(.removeExercise(item.id)) } label: {
                    Image(material: "delete")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(palette.danger)
                        .frame(width: 40, height: 40)
                        .background(palette.danger.opacity(0.14), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove exercise")
            }
            .padding(.top, 8)
        }
    }

    private func stepperRow(
        _ title: String,
        value: Int,
        lowerBound: Int,
        upperBound: Int,
        change: @escaping (Int) -> Void
    ) -> some View {
        HStack {
            Text(title)
                .font(HomeStyle.sans(.subheadline, weight: .medium))
                .foregroundStyle(palette.textPrimary)
            Spacer(minLength: 8)
            Button { change(-1) } label: {
                Image(material: "remove")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(RePhaseColors.memoryGlass, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(value <= lowerBound)
            .opacity(value <= lowerBound ? 0.4 : 1)
            .accessibilityLabel("Decrease \(title)")

            Text("\(value)")
                .font(HomeStyle.sans(.body, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.textPrimary)
                .frame(minWidth: 24)
                .accessibilityLabel("\(title): \(value)")

            Button { change(1) } label: {
                Image(material: "add")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(RePhaseColors.memoryGlass, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(value >= upperBound)
            .opacity(value >= upperBound ? 0.4 : 1)
            .accessibilityLabel("Increase \(title)")
        }
        .frame(minHeight: 50)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.textMuted.opacity(0.18)).frame(height: 1)
        }
    }

    private func moveButton(title: String, icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(material: icon)
                    .font(.system(size: 18, weight: .bold))
                Text(title)
                    .font(HomeStyle.metadata)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(RePhaseColors.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(RePhaseColors.memoryGlass, in: RePhaseButtonShape())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }

    private var rowAnchor: String {
        switch item.exerciseID.rawValue {
        case "shoulder_press": return "editor.row.shoulderPress"
        case "dumbbell_row": return "editor.row.dumbbellRow"
        case "hammer_curl": return "editor.row.hammerCurl"
        case "triceps_extension": return "editor.row.triceps"
        default: return "editor.row.\(number)"
        }
    }

    private func currentIndex(for id: UUID) -> Int? {
        itemIDs.firstIndex(of: id)
    }
}
