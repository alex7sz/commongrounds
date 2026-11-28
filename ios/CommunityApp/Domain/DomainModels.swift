import SwiftUI
import UIKit

// MARK: - Models

struct User: Identifiable, Hashable {
    let id: String
    var name: String
    var tintIndex: Int
    var tint: Color { Palette.avatarTints[tintIndex % Palette.avatarTints.count] }
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined()
    }
    var firstName: String { String(name.split(separator: " ").first ?? "") }
}

enum CommunityKind: String, CaseIterable, Identifiable {
    case city = "City", neighborhood = "Neighborhood", interest = "Interest"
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
    var postedAt: Date? = nil
    var photos: [PhotoTile] = []
    var impact: String = ""
    var caption: String = ""      // short text, shown in the feed
    var story: String = ""        // long text, shown on the news detail page
    var reactions: [Reaction: Int] = [:]
    var myReactions: Set<Reaction> = []
    var chatID: String
}

enum SkillCategory: String, CaseIterable, Identifiable {
    case tech = "Tech", language = "Language", moving = "Moving", repair = "Repair", garden = "Garden", care = "Care", learning = "Learning"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .tech: return "laptopcomputer"
        case .language: return "character.bubble.fill"
        case .moving: return "shippingbox.fill"
        case .repair: return "wrench.and.screwdriver.fill"
        case .garden: return "leaf.fill"
        case .care: return "heart.fill"
        case .learning: return "book.fill"
        }
    }
    var tint: Color {
        switch self {
        case .tech: return Palette.sky
        case .language: return Palette.plum
        case .moving: return Palette.terracotta
        case .repair: return Palette.sun
        case .garden: return Palette.moss
        case .care: return Color(hex: 0xC9596B)
        case .learning: return Palette.primary
        }
    }
}

struct SkillRequest: Identifiable, Hashable {
    let id: String
    var title: String
    var details: String
    var category: SkillCategory
    var requesterID: String
    var communityID: String
    var when: String
    var helperIDs: [String]
    var needed: Int
    var chatID: String
}

enum ResourceCategory: String, CaseIterable, Identifiable {
    case electronics = "Electronics", furniture = "Furniture", food = "Food", bikes = "Bikes", books = "Books", garden = "Garden", other = "Other"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .electronics: return "display"
        case .furniture: return "chair.lounge.fill"
        case .food: return "carrot.fill"
        case .bikes: return "bicycle"
        case .books: return "book.fill"
        case .garden: return "leaf.fill"
        case .other: return "shippingbox.fill"
        }
    }
    var gradient: (Color, Color) {
        switch self {
        case .electronics: return Palette.gradients[2]
        case .furniture: return Palette.gradients[3]
        case .food: return Palette.gradients[1]
        case .bikes: return Palette.gradients[5]
        case .books: return Palette.gradients[0]
        case .garden: return Palette.gradients[4]
        case .other: return Palette.gradients[1]
        }
    }
}

struct ResourceItem: Identifiable, Hashable {
    let id: String
    var title: String
    var details: String
    var category: ResourceCategory
    var ownerID: String
    var communityID: String
    var place: String
    var distance: String
    var reservedByID: String? = nil
    var postedAgo: String
    var imageName: String? { UIImage(named: "res-" + id) != nil ? "res-" + id : nil }
}

enum ChatKind: String { case event = "Events", skill = "Help", resource = "Sharing", community = "Community", direct = "Direct" }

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
}

enum AppTab: Hashable { case feed, events, skills, resources, messages }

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
