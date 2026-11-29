import SwiftUI

// MARK: - Interests (picked at sign-up) and the recommendations built on them

enum Interest: String, CaseIterable, Identifiable {
    // The first six keep their old raw values: they are stored in profiles.
    case nature = "Clean-ups & nature", sport = "Running & sport", cycling = "Cycling"
    case garden = "Gardening", repair = "Repair & upcycling", social = "Neighbors & games"
    case hiking = "Hiking & outdoors", yoga = "Yoga & wellbeing", cooking = "Cooking & baking", foodSharing = "Food sharing"
    case music = "Music & concerts", art = "Art & crafts", books = "Books & reading", languages = "Languages"
    case tutoring = "Tutoring & school", kids = "Kids & families", seniors = "Seniors & company", pets = "Animals & pets"
    case tech = "Tech & coding", photo = "Photography", zeroWaste = "Zero waste", secondHand = "Second-hand & swaps"
    case charity = "Volunteering & charity", newcomers = "Newcomers & integration", film = "Film & theatre"
    case teamSports = "Football & team sports", swimming = "Swimming & water", markets = "Markets & festivals"

    var id: String { rawValue }

    /// Sections of the picker.
    static let groups: [(title: String, items: [Interest])] = [
        ("Outdoors & sport", [.nature, .sport, .cycling, .hiking, .teamSports, .swimming, .yoga, .garden]),
        ("Food & home", [.cooking, .foodSharing, .repair, .zeroWaste, .secondHand]),
        ("Culture & creativity", [.music, .art, .books, .film, .photo, .markets, .tech]),
        ("People & community", [.social, .languages, .tutoring, .kids, .seniors, .pets, .newcomers, .charity]),
    ]

    var symbol: String {
        switch self {
        case .nature: return "leaf.fill"
        case .sport: return "figure.run"
        case .cycling: return "bicycle"
        case .garden: return "camera.macro"
        case .repair: return "wrench.and.screwdriver.fill"
        case .social: return "dice.fill"
        case .hiking: return "figure.hiking"
        case .yoga: return "figure.yoga"
        case .cooking: return "fork.knife"
        case .foodSharing: return "basket.fill"
        case .music: return "music.note"
        case .art: return "paintpalette.fill"
        case .books: return "book.fill"
        case .languages: return "text.bubble.fill"
        case .tutoring: return "graduationcap.fill"
        case .kids: return "teddybear.fill"
        case .seniors: return "cup.and.saucer.fill"
        case .pets: return "pawprint.fill"
        case .tech: return "laptopcomputer"
        case .photo: return "camera.fill"
        case .zeroWaste: return "arrow.3.trianglepath"
        case .secondHand: return "tshirt.fill"
        case .charity: return "heart.fill"
        case .newcomers: return "globe.europe.africa.fill"
        case .film: return "theatermasks.fill"
        case .teamSports: return "soccerball"
        case .swimming: return "figure.pool.swim"
        case .markets: return "storefront.fill"
        }
    }

    /// Words that mark a community, event, request or offer as related. A word matches at its start
    /// ("cycl" finds "cycling"); a trailing "|" means the whole word ("read|" does not find "ready").
    var keywords: [String] {
        switch self {
        case .nature: return ["clean up", "cleanup", "litter", "plastic", "trash", "tree", "nature", "forest", "park|", "parks", "river", "lake"]
        case .sport: return ["run", "sport", "fitness", "jog", "marathon", "8k", "15k", "workout", "training"]
        case .cycling: return ["bike", "cycl", "ride|", "bicycle", "critical mass"]
        case .garden: return ["garden", "plant", "seed", "herb", "tomato", "flower", "apple", "fruit", "vegetable", "compost"]
        case .repair: return ["repair", "fix", "upcycl", "tool", "sew", "mend"]
        case .social: return ["game", "board", "chess", "social", "neighbo", "party"]
        case .hiking: return ["hik", "trail", "mountain", "outdoor", "alps"]
        case .yoga: return ["yoga", "meditat", "wellbeing", "mindful", "relax"]
        case .cooking: return ["cook", "bak", "recipe", "kitchen", "dinner", "brunch", "cake"]
        case .foodSharing: return ["food", "tafel", "pasta", "rice", "canned", "apple", "bread", "grocer", "harvest"]
        case .music: return ["music", "concert", "band|", "choir", "sing", "guitar", "piano"]
        case .art: return ["art|", "arts", "artist", "craft", "paint", "draw", "knit", "pottery", "diy|", "creative"]
        case .books: return ["book", "read|", "reading", "library", "novel"]
        case .languages: return ["german", "english", "language", "conversation", "translat", "speak"]
        case .tutoring: return ["tutor", "math", "school", "homework", "teach", "lesson", "student", "notebook"]
        case .kids: return ["kid", "child", "toy", "famil", "baby", "playground", "puzzle"]
        case .seniors: return ["senior", "elder", "care home", "lonel", "visitor"]
        case .pets: return ["pet|", "pets", "dog", "cat|", "animal"]
        case .tech: return ["laptop", "phone", "computer", "tech", "coding", "program", "monitor", "email", "digital"]
        case .photo: return ["photo", "camera"]
        case .zeroWaste: return ["zero waste", "waste", "recycl", "upcycl", "sustainab", "plastic", "reuse"]
        case .secondHand: return ["second hand", "secondhand", "swap", "clothes", "clothing", "coat", "jacket", "boots", "flea", "donat"]
        case .charity: return ["charity", "volunteer", "donat", "tafel", "nonprofit", "shelter"]
        case .newcomers: return ["refugee", "newcomer", "integration", "migrant", "welcome"]
        case .film: return ["film", "movie", "cinema", "theat", "drama"]
        case .teamSports: return ["football", "soccer", "volleyball", "basketball", "team", "match|"]
        case .swimming: return ["swim", "lake", "isar", "pool", "bath|"]
        case .markets: return ["market", "festival", "fair|", "flea", "stall", "bazaar"]
        }
    }
}

enum Recommender {
    /// Lower-case, punctuation turned into spaces, padded, so word starts can be found with `contains`.
    private static func normalized(_ s: String) -> String {
        var chars: [Character] = []
        for ch in s.lowercased() { chars.append(ch.isLetter || ch.isNumber ? ch : " ") }
        let words = String(chars).split(separator: " ").joined(separator: " ")
        return " " + words + " "
    }

    private static func found(_ keyword: String, in hay: String) -> Bool {
        keyword.hasSuffix("|") ? hay.contains(" " + keyword.dropLast() + " ") : hay.contains(" " + keyword)
    }

    /// The interests (in the given order) that something is about.
    /// A keyword in the `title` is enough. In the `details` one word is only a passing mention ("a walk in the garden"
    /// does not make a care-home visit a gardening thing), so it takes two different keywords there.
    static func matches(title: String, details: String = "", interests: [Interest]) -> [Interest] {
        guard !interests.isEmpty else { return [] }
        let head = normalized(title), body = normalized(details)
        return interests.filter { i in
            i.keywords.contains { found($0, in: head) } || i.keywords.filter { found($0, in: body) }.count >= 2
        }
    }
}

extension Store {
    /// What the user picked at sign-up (or later in the profile).
    var myInterests: [Interest] { interests.compactMap(Interest.init(rawValue:)) }

    func matches(event e: Event) -> [Interest] {
        Recommender.matches(title: "\(e.title) \(e.type.rawValue) \(community(e.communityID)?.name ?? "")", details: e.details, interests: myInterests)
    }
    /// Only interest communities are recommended (cities and neighborhoods are about places, not topics).
    func matches(community c: Community, interests picked: [Interest]? = nil) -> [Interest] {
        guard c.kind == .interest else { return [] }
        return Recommender.matches(title: c.name, details: c.details, interests: picked ?? myInterests)
    }
    func matches(wanted w: WantedRequest) -> [Interest] {
        Recommender.matches(title: "\(w.title) \(w.category.rawValue) \(w.organization ?? "")", details: w.details, interests: myInterests)
    }
    func matches(offer o: OfferItem) -> [Interest] {
        Recommender.matches(title: "\(o.title) \(o.category.rawValue) \(o.place)", details: o.details, interests: myInterests)
    }
}

/// Why something is shown: the interest it matches.
struct ForYouPill: View {
    let interest: Interest
    var onImage = false
    var body: some View {
        HStack(spacing: 4) {
            Text(interest.rawValue).font(.app(12, .semibold)).lineLimit(1)
        }
        .foregroundStyle(Palette.primary)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(onImage ? AnyShapeStyle(Palette.surface) : AnyShapeStyle(Palette.primary.opacity(0.12)), in: Capsule())
    }
}
