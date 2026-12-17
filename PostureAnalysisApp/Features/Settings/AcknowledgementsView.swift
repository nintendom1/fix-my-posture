import SwiftUI

/// Licenses for third-party material that ships inside the app. The app icon's posture badge is a modified
/// Tabler Icons `body-scan`, whose MIT license requires its notice to travel with every copy.
/// Keep this text in sync with THIRD_PARTY_NOTICES.md.
struct AcknowledgementsView: View {
    @Environment(\.dismiss) private var dismiss
    var wrapsInNavigationStack = true

    private static let tablerURL = "https://github.com/tabler/tabler-icons"

    private static let tablerLicense = """
        MIT License

        Copyright (c) 2020-2026 Paweł Kuna

        Permission is hereby granted, free of charge, to any person obtaining a copy \
        of this software and associated documentation files (the "Software"), to deal \
        in the Software without restriction, including without limitation the rights \
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell \
        copies of the Software, and to permit persons to whom the Software is \
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all \
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR \
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, \
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE \
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER \
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, \
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE \
        SOFTWARE.
        """

    var body: some View {
        Group {
            if wrapsInNavigationStack {
                NavigationStack { content }
            } else {
                content
            }
        }
    }

    private var content: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Tabler Icons")
                        .font(HomeStyle.serif(.title3, weight: .medium))
                    Text("The app icon\u{2019}s posture badge is a modified version of the Tabler Icons \u{201C}body-scan\u{201D} glyph.")
                        .font(.body)
                    // Keep the existing icon notice as selectable text.
                    Text(Self.tablerURL)
                        .font(.footnote)
                        .foregroundStyle(RePhaseColors.mutedInk)
                        .textSelection(.enabled)
                    Text(Self.tablerLicense)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .homeGlass(opacity: 0.6)

                    Divider()
                    Text("Character Artwork")
                        .font(HomeStyle.serif(.title3, weight: .medium))
                    Text("The companion portraits and the app icon are rendered from these sprite packs.")
                        .font(.body)
                    ForEach(CharacterArtCredits.all) { credit in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(credit.title)
                                .font(.headline)
                            Text(credit.author)
                                .font(.subheadline)
                            Text(credit.terms)
                                .font(.footnote)
                                .foregroundStyle(RePhaseColors.mutedInk)
                            Link("Original page — \(credit.title)", destination: credit.sourceURL)
                                .font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Divider()
                    Text("Exercise Photography")
                        .font(HomeStyle.serif(.title3, weight: .medium))
                    Text("These photographs are cropped and resized for exercise thumbnails.")
                        .font(.body)
                    ForEach(ExercisePhotography.all) { photograph in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(photograph.exerciseName)
                                .font(.headline)
                            Text("\(photograph.photographer) / \(photograph.source)")
                                .font(.subheadline)
                            Text(photograph.license)
                                .font(.footnote)
                                .foregroundStyle(RePhaseColors.mutedInk)
                            // The system browser opens only after an explicit tap.
                            Link("Original photograph — \(photograph.exerciseName)", destination: photograph.sourceURL)
                                .font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Divider()
                    MusicCreditsView()
                    Divider()
                    Text("Backdrop Photography")
                        .font(HomeStyle.serif(.title3, weight: .medium))
                    Text("The story scene backdrop is a cropped photograph.")
                        .font(.body)
                    ForEach(BackdropCredits.all) { credit in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(credit.title)
                                .font(.headline)
                            Text("\(credit.photographer) / \(credit.source)")
                                .font(.subheadline)
                            Text(credit.license)
                                .font(.footnote)
                                .foregroundStyle(RePhaseColors.mutedInk)
                            Link("Original photograph — \(credit.title)", destination: credit.sourceURL)
                                .font(.subheadline)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text("The appearance of U.S. Department of War (DoW) visual information does not imply or constitute DoW endorsement.")
                        .font(.footnote)
                        .foregroundStyle(RePhaseColors.mutedInk)
                }
                .padding(20)
            }
            .foregroundStyle(RePhaseColors.ink)
            .lightMenuScreen()
            .navigationTitle("Acknowledgements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    TapButton("Done", cue: .menuBack) { dismiss() }
                        .accessibilityIdentifier("acknowledgementsDoneButton")
                }
            }
    }
}
