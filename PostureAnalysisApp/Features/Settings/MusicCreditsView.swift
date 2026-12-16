import SwiftUI

/// One credited music source. Keep in sync with THIRD_PARTY_NOTICES.md and Design/Audio/SOURCES.md.
struct MusicCredit: Identifiable, Equatable {
    let artist: String
    let work: String
    let terms: String
    var note: String? = nil
    let url: URL?

    var id: String { artist }

    static let all: [MusicCredit] = [
        MusicCredit(
            artist: "Lite Saturation",
            work: "Sparkling Twilight",
            terms: "CC BY-ND 4.0",
            note: "Played unmodified as background music. No animation is synchronized to it (decision of 2026-12-14).",
            url: URL(string: "https://freemusicarchive.org/music/lite-saturation/shimmer-of-affection/sparkling-twilight-background-piano-instrumental/")
        ),
        MusicCredit(
            artist: "juanjo_sound",
            work: "Starlight Platformer Music Pack",
            terms: "Used with the author's permission",
            url: nil
        )
    ]
}

/// The Music section of the acknowledgements.
struct MusicCreditsView: View {
    var credits: [MusicCredit] = MusicCredit.all

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Music")
                .font(HomeStyle.serif(.title3, weight: .medium))
            ForEach(credits) { credit in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(credit.work) by \(credit.artist)")
                        .font(.subheadline.weight(.semibold))
                    Text(credit.terms)
                        .font(.footnote)
                        .foregroundStyle(RePhaseColors.mutedInk)
                    if let note = credit.note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(RePhaseColors.mutedInk)
                    }
                    if let url = credit.url {
                        Link(url.absoluteString, destination: url)
                            .font(.footnote)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
