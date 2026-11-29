import SwiftUI
import UIKit

// MARK: - Models

struct User: Identifiable, Hashable {
    let id: String
    var name: String
    var tintIndex: Int
    /// Profile photo uploaded by the person (live mode). nil: the bundled demo picture or the initials.
    var photoURL: URL? = nil
    var tint: Color { Palette.avatarTints[tintIndex % Palette.avatarTints.count] }
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined()
    }
    var firstName: String { String(name.split(separator: " ").first ?? "") }
    /// The bundled profile picture of the demo people, found by first name ("avatar-lena"). nil for everyone else.
    var avatarImage: UIImage? { UIImage(named: "avatar-" + firstName.lowercased()) }
}

enum CommunityKind: String, CaseIterable, Identifiable {
    case city = "City", neighborhood = "Neighborhood", interest = "Other"
    var id: String { rawValue }
}

extension Community {
    var imageName: String? { UIImage(named: "comm-" + id) != nil ? "comm-" + id : nil }
}

struct Community: Identifiable, Hashable {
    let id: String
    var name: String
    var kind: CommunityKind
    var symbol: String
    var tint: Color
    var details: String
    var members: Int
    var latitude: Double
    var longitude: Double
    var radiusMeters: Double
    var distanceKm: Double
    var impact: String
    /// I am an admin of this community (can edit, manage members, delete).
    var isAdmin = false
    /// A seeded demo community: its location is fixed and it can't be deleted.
    var isSeeded = false
}

enum EventType: String, CaseIterable, Identifiable {
    case cleanup = "Clean-up", sport = "Sport", garden = "Gardening", repair = "Repair", social = "Social", cycling = "Cycling"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .cleanup: return "trash.fill"
        case .sport: return "figure.run"
        case .garden: return "leaf.fill"
        case .repair: return "wrench.and.screwdriver.fill"
        case .social: return "person.3.fill"
        case .cycling: return "bicycle"
        }
    }
    var gradient: (Color, Color) {
        switch self {
        case .cleanup: return Palette.gradients[0]
        case .sport: return Palette.gradients[2]
        case .garden: return Palette.gradients[4]
        case .repair: return Palette.gradients[3]
        case .social: return Palette.gradients[1]
        case .cycling: return Palette.gradients[5]
        }
    }
    var photoPrefix: String { "ev-" + String(describing: self) }
    var photoCount: Int {
        switch self { case .cleanup, .garden, .social: return 5; default: return 3 }
    }
    func photoName(_ i: Int) -> String { "\(photoPrefix)-\(((i % photoCount) + photoCount) % photoCount)" }
    var defaultImpact: String {
        switch self {
        case .cleanup: return "9 bags of litter collected"
        case .sport: return "28 km moved together"
        case .garden: return "15 plants in the ground"
        case .repair: return "11 items fixed, not thrown away"
        case .social: return "42 neighbors met"
        case .cycling: return "120 km on two wheels"
        }
    }
}

enum Reaction: String, CaseIterable, Identifiable {
    case party = "🎉", heart = "❤️", wow = "🤩"
    var id: String { rawValue }
}

enum EventStatus { case upcoming, completed, cancelled }

struct PhotoTile: Identifiable, Hashable {
    let id = UUID()
    var symbol: String
    var gradientIndex: Int
    var imageName: String? = nil
    /// An uploaded photo (live mode).
    var url: URL? = nil
    /// A photo picked on this phone (mock mode).
    var uiImage: UIImage? = nil
    /// The photo's id on the backend (live mode), needed to reorder or delete it.
    var serverID: String? = nil
    /// Who added the photo.
    var uploaderID: String? = nil
    /// Stays the same when the events are loaded again (`id` is new every time), so saved photos can be matched.
    var key: String { serverID ?? id.uuidString }
    var c1: Color { Palette.gradients[gradientIndex % Palette.gradients.count].0 }
    var c2: Color { Palette.gradients[gradientIndex % Palette.gradients.count].1 }
}

struct Event: Identifiable, Hashable {
    let id: String
    var title: String
    var details: String
    var communityID: String
    var organizerID: String
    var date: Date
    var place: String
    var latitude: Double
    var longitude: Double
    var type: EventType
    var attendeeIDs: [String]
    var status: EventStatus = .upcoming
    var posted: Bool = false
    var organizerIsCharity = false
    var postedAt: Date? = nil
    var photos: [PhotoTile] = []
    var impact: String = ""
    /// The metric and amount the organizer recorded when posting (the first one), so the post can be edited.
    var impactSlug: String? = nil
    var impactAmount: Double? = nil
    var caption: String = ""      // short text, shown in the feed
    var story: String = ""        // long text, shown on the news detail page
    var reactions: [Reaction: Int] = [:]
    var myReactions: Set<Reaction> = []
    var chatID: String
    /// Most people it takes, the organizer not counted. nil means no limit.
    var capacity: Int? = nil
    /// Set while the organizer is calling for more people ("needs people" card in the feed).
    var reminderAt: Date? = nil
    var reminderMessage: String = ""
    /// Set for requests and offers; nil for real events.
    var exchange: ExchangeKind? = nil

    /// A planned event whose time has passed. Only the people who took part see it.
    var isPastDue: Bool { exchange == nil && status == .upcoming && date < Date() }
    func isVisible(to userID: String) -> Bool { !isPastDue || organizerID == userID || attendeeIDs.contains(userID) }

    /// People who joined, the organizer not counted.
    var joinedCount: Int { attendeeIDs.filter { $0 != organizerID }.count }
    var spotsLeft: Int? { capacity.map { max(0, $0 - joinedCount) } }
    var isFull: Bool { spotsLeft == 0 }
    /// A reminder card is shown only while it is still true: planned, not started, spots left (same rule as the backend).
    var hasActiveReminder: Bool {
        guard reminderAt != nil, status == .upcoming, !isFull else { return false }
        return exchange != nil || date > Date()   // an open request has no start time
    }
}

/// A request or an offer that is shown in the newsfeed next to events (not in the Events tab).
enum ExchangeKind { case need, offer }

/// What a charity or neighbor is searching for (the "Wanted" tab).
enum WantedCategory: String, CaseIterable, Identifiable {
    case food = "Food", clothing = "Clothing", household = "Household", hygiene = "Hygiene", toys = "Toys", school = "School"
    // wanted and time, not things
    case tutoring = "Tutoring", tech = "Tech help", repair = "Repair", care = "Company", other = "Other"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .food: return "carrot.fill"
        case .clothing: return "tshirt.fill"
        case .household: return "house.fill"
        case .hygiene: return "drop.fill"
        case .toys: return "teddybear.fill"
        case .school: return "pencil.and.ruler.fill"
        case .tutoring: return "graduationcap.fill"
        case .tech: return "laptopcomputer"
        case .repair: return "wrench.and.screwdriver.fill"
        case .care: return "heart.fill"
        case .other: return "shippingbox.fill"
        }
    }
    var tint: Color {
        switch self {
        case .food: return Palette.moss
        case .clothing: return Palette.plum
        case .household: return Palette.sky
        case .hygiene: return Palette.primary
        case .toys: return Palette.sun
        case .school: return Color(hex: 0x9A7BB0)
        case .tutoring: return Color(hex: 0x6B7FA6)
        case .tech: return Palette.sky
        case .repair: return Palette.sun
        case .care: return Color(hex: 0xC9596B)
        case .other: return Palette.terracotta
        }
    }
}

extension WantedCategory {
    /// Default for the helper checkpoints on a request.
    var emoji: String {
        switch self {
        case .food: return "🥫"
        case .clothing: return "🧥"
        case .household: return "🛋️"
        case .hygiene: return "🧼"
        case .toys: return "🧸"
        case .school: return "🎒"
        case .tutoring: return "📚"
        case .tech: return "💻"
        case .repair: return "🔧"
        case .care: return "🤝"
        case .other: return "📦"
        }
    }
}

struct WantedRequest: Identifiable, Hashable {
    let id: String
    var title: String
    var details: String
    var category: WantedCategory
    var requesterID: String
    var communityID: String
    var when: String              // drop-off / needed-by, free text
    var helperIDs: [String]       // helpers confirmed by the requester ("Help done"), this drives the counter
    var needed: Int               // rough number of donors wanted
    var chatID: String
    var emojis: [String]? = nil           // 4 checkpoint emojis chosen by the requester
    var closed = false                    // requester marked it as fulfilled
    var pendingHelperIDs: [String] = []   // offered to help, chat open, not yet confirmed
    var organization: String? = nil   // charity that is searching, if any
    var place: String = ""            // where to drop things off
    var photos: [PhotoTile] = []      // pictures of what is needed, first = cover
}

/// Same categories as the Wanted tab, so offers and requests can be matched one to one.
enum OfferCategory: String, CaseIterable, Identifiable {
    case food = "Food", clothing = "Clothing", household = "Household", hygiene = "Hygiene", toys = "Toys", school = "School"
    case tutoring = "Tutoring", tech = "Tech help", repair = "Repair", care = "Company", other = "Other"
    /// Offers of time or know-how rather than things.
    var isSkill: Bool { [.tutoring, .tech, .repair, .care].contains(self) }
    static var things: [OfferCategory] { allCases.filter { !$0.isSkill } }
    static var skills: [OfferCategory] { allCases.filter { $0.isSkill || $0 == .other } }
    var id: String { rawValue }
    private var wanted: WantedCategory { WantedCategory(rawValue: rawValue) ?? .food }
    var symbol: String { wanted.symbol }
    var gradient: (Color, Color) {
        switch self {
        case .food: return Palette.gradients[1]
        case .clothing: return Palette.gradients[0]
        case .household: return Palette.gradients[3]
        case .hygiene: return Palette.gradients[2]
        case .toys: return Palette.gradients[5]
        case .school: return Palette.gradients[4]
        case .tutoring: return Palette.gradients[2]
        case .tech: return Palette.gradients[0]
        case .repair: return Palette.gradients[1]
        case .care: return Palette.gradients[3]
        case .other: return Palette.gradients[1]
        }
    }
}

extension WantedRequest {
    /// Checkpoints on the progress line: one per person needed, at most 4.
    static func checkpointCount(needed: Int) -> Int { min(max(needed, 1), 4) }
    /// Which of the 4 stored emojis belong to the checkpoints. With fewer than 4 the last one (the finish) is always kept.
    static func emojiSlots(count: Int) -> [Int] { count >= 4 ? [0, 1, 2, 3] : Array(0..<(count - 1)) + [3] }

    /// Enough confirmed helpers, or closed by the requester. Fulfilled requests leave the "All" list.
    var isFulfilled: Bool { closed || helperIDs.count >= needed }
    /// Always 4 emojis, one per checkpoint (25 / 50 / 75 / 100 %).
    var checkpointEmojis: [String] {
        guard let e = emojis, e.count == 4 else { return Array(repeating: category.emoji, count: 4) }
        return e
    }
}

struct OfferItem: Identifiable, Hashable {
    let id: String
    var title: String
    var details: String
    var category: OfferCategory
    var ownerID: String
    var communityID: String
    var place: String
    var distance: String
    var reservedByID: String? = nil
    var postedAgo: String
    var pickup: String = ""              // free text: when it can be picked up
    var interestedIDs: [String] = []     // people who wrote to the owner, chat is open
    var givenToID: String? = nil         // set when the owner confirms "Handed over"
    var photos: [PhotoTile] = []         // uploaded photos, in order (live mode)
    var imageName: String? { UIImage(named: "res-" + id) != nil ? "res-" + id : nil }
    var isGiven: Bool { givenToID != nil }
    /// Photo the owner added when posting in mock mode (stored on the device).
    var userPhoto: UIImage? { UIImage(contentsOfFile: URL.documentsDirectory.appending(path: "offer-\(id).jpg").path) }
}

extension EventType: FilterCategory {
    var title: String { rawValue }
    var tint: Color { gradient.0 }
}

enum ChatKind: String { case event = "Events", wanted = "Wanted", offered = "Offered", community = "Community", direct = "Direct" }

struct Message: Identifiable, Hashable {
    let id = UUID()
    var senderID: String
    var text: String
    var date: Date
}

struct Chat: Identifiable, Hashable {
    let id: String
    var title: String
    var subtitle: String
    var kind: ChatKind
    var communityID: String?
    var memberIDs: [String]
    var messages: [Message]
    var unread: Int = 0
    var symbol: String
    var tint: Color
    /// The post or community this conversation came from. Direct chats have no origin.
    var originID: String? = nil
    var helpID: String? = nil     // wanted request this private chat belongs to
    var helperID: String? = nil   // the helper in that chat
    var offerID: String? = nil    // offer this private chat is about
    var askerID: String? = nil    // the person who asked for the offer in that chat
}

enum AppTab: Hashable { case feed, events, exchange, messages }

// MARK: - Helpers

extension Date {
    var dayLabel: String { formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
    var timeLabel: String { formatted(date: .omitted, time: .shortened) }
    var dayNumber: String { formatted(.dateTime.day()) }
    var monthShort: String { formatted(.dateTime.month(.abbreviated)).uppercased() }
    var ago: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: self, relativeTo: Date())
    }
}

extension Event {
    /// Stable cover photo per event, so cards don't all look the same.
    var coverName: String { type.photoName(id.unicodeScalars.reduce(0) { $0 + Int($1.value) }) }
}

/// Navigation values to jump between an offer and a matching request.
struct WantedRef: Hashable { let id: String }
struct OfferRef: Hashable { let id: String }
