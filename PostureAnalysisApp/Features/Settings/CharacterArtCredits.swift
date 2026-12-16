import Foundation

/// Credits for the character artwork that ships in the app, shown in Acknowledgements.
/// Keep these records synchronized with THIRD_PARTY_NOTICES.md and
/// Design/NotificationCharacter/Source/README.md.
struct CharacterArtCredit: Identifiable {
    let id: String
    let title: String
    let author: String
    let sourceURL: URL
    let terms: String
}

enum CharacterArtCredits {
    static let all: [CharacterArtCredit] = [
        CharacterArtCredit(
            id: "chibi",
            title: "Female Character Chibi Sprite",
            author: "dicortesia",
            sourceURL: URL(string: "https://dicortesia.itch.io/female-character-chibi")!,
            terms: "Free to use, including commercial projects, and to alter. Not for resale or NFTs."
        ),
        CharacterArtCredit(
            id: "sutemo",
            title: "Female Character Sprite for Visual Novel",
            author: "Sutemo",
            sourceURL: URL(string: "https://sutemo.itch.io/female-character")!,
            terms: "Free for personal and commercial projects. Not for resale on its own."
        )
    ]
}
