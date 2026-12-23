import SwiftUI

/// Every line shown so far, in the same two styles.
struct StoryHistoryView: View {
    let lines: [StoryLine]
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(lines) { line in
                            VStack(alignment: .leading, spacing: 4) {
                                if let label = line.label {
                                    Text(label)
                                        .font(HomeStyle.caption)
                                        .tracking(1)
                                        .foregroundStyle(HomeStyle.muted)
                                        .accessibilityHidden(true)
                                }
                                Text(line.text)
                                    .font(line.isNarration ? HomeStyle.serif(.body).italic() : HomeStyle.serif(.body))
                                    .foregroundStyle(line.isNarration ? HomeStyle.muted : HomeStyle.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(line.spokenText)
                            .id(line.id)
                        }
                    }
                    .padding(HomeStyle.margin)
                }
                .onAppear { if let last = lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
            .background(HomeBackground().reachesSheetEdges())
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    TapButton("Done", cue: .menuBack, action: onDone).accessibilityIdentifier("story.history.done")
                }
            }
            .overlay {
                if lines.isEmpty {
                    Text("Nothing has been said yet.")
                        .font(HomeStyle.body)
                        .foregroundStyle(HomeStyle.muted)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
