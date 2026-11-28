import SwiftUI

enum MockData {
    static func day(_ offset: Int, _ hour: Int = 10) -> Date {
        let cal = Calendar.current
        let d = cal.date(byAdding: .day, value: offset, to: Date())!
        return cal.date(bySettingHour: hour, minute: 0, second: 0, of: d)!
    }
    static func minutesAgo(_ m: Int) -> Date { Date().addingTimeInterval(-Double(m) * 60) }

    static let users: [User] = [
        User(id: "me", name: "Julia Raithel", tintIndex: 1),
        User(id: "anna", name: "Anna Keller", tintIndex: 0),
        User(id: "tobi", name: "Tobias Maier", tintIndex: 2),
        User(id: "lena", name: "Lena Schmid", tintIndex: 3),
        User(id: "murat", name: "Murat Yilmaz", tintIndex: 4),
        User(id: "sofia", name: "Sofia Bauer", tintIndex: 5),
        User(id: "jonas", name: "Jonas Weber", tintIndex: 2),
        User(id: "mira", name: "Mira Hofer", tintIndex: 1),
        User(id: "david", name: "David Lang", tintIndex: 0),
        User(id: "emma", name: "Emma Pauli", tintIndex: 3),
        User(id: "hannes", name: "Hannes Frank", tintIndex: 4),
    ]

    static let communities: [Community] = [
        Community(id: "munich", name: "Munich", kind: .city, symbol: "building.2.fill", tint: Palette.terracotta,
                  details: "All of Munich: citywide events, swaps and neighbors helping neighbors.",
                  members: 4820, latitude: 48.137, longitude: 11.575, radiusMeters: 9000, distanceKm: 0,
                  impact: "312 events · 1.8 t litter collected"),
        Community(id: "garching", name: "Garching", kind: .city, symbol: "building.2.fill", tint: Palette.sky,
                  details: "Campus town north of Munich: research, students and a lot of bike paths.",
                  members: 214, latitude: 48.2497, longitude: 11.6513, radiusMeters: 4500, distanceKm: 6.5,
                  impact: ""),
        Community(id: "dachau", name: "Dachau", kind: .city, symbol: "building.2.fill", tint: Palette.plum,
                  details: "Old town, artists' colony and the Amper meadows.",
                  members: 530, latitude: 48.2599, longitude: 11.4342, radiusMeters: 6000, distanceKm: 16,
                  impact: ""),
        Community(id: "freising", name: "Freising", kind: .city, symbol: "building.2.fill", tint: Palette.moss,
                  details: "Cathedral hill, university campus Weihenstephan and the Isar.",
                  members: 640, latitude: 48.4028, longitude: 11.7489, radiusMeters: 7000, distanceKm: 22,
                  impact: ""),
        Community(id: "freimann", name: "Freimann", kind: .neighborhood, symbol: "house.fill", tint: Palette.moss,
                  details: "Our corner of the north: Fröttmaninger Heide, Ackermannbogen and everything in between.",
                  members: 386, latitude: 48.196, longitude: 11.610, radiusMeters: 1800, distanceKm: 0.4,
                  impact: "41 events · 420 kg litter collected"),
        Community(id: "running", name: "Running Club Munich", kind: .interest, symbol: "figure.run", tint: Palette.sky,
                  details: "Weekly runs along the Isar, all paces welcome. Coffee afterwards, always.",
                  members: 1240, latitude: 48.150, longitude: 11.590, radiusMeters: 7000, distanceKm: 2.1,
                  impact: "9,800 km run together"),
        Community(id: "altstadt", name: "Altstadt-Lehel", kind: .neighborhood, symbol: "house.fill", tint: Palette.terracotta,
                  details: "Stadtbezirk 1 of Munich.",
                  members: 511, latitude: 48.1410, longitude: 11.5828, radiusMeters: 1800, distanceKm: 6.4,
                  impact: ""),
        Community(id: "isarvorstadt", name: "Ludwigsvorstadt-Isarvorstadt", kind: .neighborhood, symbol: "house.fill", tint: Palette.moss,
                  details: "Stadtbezirk 2 of Munich.",
                  members: 334, latitude: 48.1328, longitude: 11.5642, radiusMeters: 1800, distanceKm: 7.8,
                  impact: ""),
        Community(id: "maxvorstadt", name: "Maxvorstadt", kind: .neighborhood, symbol: "house.fill", tint: Palette.sky,
                  details: "Stadtbezirk 3 of Munich.",
                  members: 584, latitude: 48.1487, longitude: 11.5683, radiusMeters: 1800, distanceKm: 6.1,
                  impact: ""),
        Community(id: "schwabing", name: "Schwabing-West", kind: .neighborhood, symbol: "house.fill", tint: Palette.plum,
                  details: "Stadtbezirk 4 of Munich.",
                  members: 846, latitude: 48.1656, longitude: 11.5692, radiusMeters: 1800, distanceKm: 4.5,
                  impact: ""),
        Community(id: "haidhausen", name: "Au-Haidhausen", kind: .neighborhood, symbol: "house.fill", tint: Palette.sun,
                  details: "Stadtbezirk 5 of Munich.",
                  members: 229, latitude: 48.1333, longitude: 11.5968, radiusMeters: 1800, distanceKm: 7.0,
                  impact: ""),
        Community(id: "sendling", name: "Sendling", kind: .neighborhood, symbol: "house.fill", tint: Palette.terracotta,
                  details: "Stadtbezirk 6 of Munich.",
                  members: 254, latitude: 48.1107, longitude: 11.5491, radiusMeters: 1800, distanceKm: 10.5,
                  impact: ""),
        Community(id: "westpark", name: "Sendling-Westpark", kind: .neighborhood, symbol: "house.fill", tint: Palette.moss,
                  details: "Stadtbezirk 7 of Munich.",
                  members: 728, latitude: 48.1112, longitude: 11.5211, radiusMeters: 1800, distanceKm: 11.5,
                  impact: ""),
        Community(id: "schwanthalerhoehe", name: "Schwanthalerhöhe", kind: .neighborhood, symbol: "house.fill", tint: Palette.sky,
                  details: "Stadtbezirk 8 of Munich.",
                  members: 276, latitude: 48.1361, longitude: 11.5398, radiusMeters: 1800, distanceKm: 8.5,
                  impact: ""),
        Community(id: "neuhausen", name: "Neuhausen-Nymphenburg", kind: .neighborhood, symbol: "house.fill", tint: Palette.plum,
                  details: "Stadtbezirk 9 of Munich.",
                  members: 554, latitude: 48.1603, longitude: 11.5204, radiusMeters: 1800, distanceKm: 7.7,
                  impact: ""),
        Community(id: "moosach", name: "Moosach", kind: .neighborhood, symbol: "house.fill", tint: Palette.sun,
                  details: "Stadtbezirk 10 of Munich.",
                  members: 776, latitude: 48.1789, longitude: 11.5031, radiusMeters: 1800, distanceKm: 8.1,
                  impact: ""),
        Community(id: "milbertshofen", name: "Milbertshofen-Am Hart", kind: .neighborhood, symbol: "house.fill", tint: Palette.terracotta,
                  details: "Stadtbezirk 11 of Munich.",
                  members: 239, latitude: 48.1955, longitude: 11.5662, radiusMeters: 1800, distanceKm: 3.2,
                  impact: ""),
        Community(id: "schwabingfreimann", name: "Schwabing-Freimann", kind: .neighborhood, symbol: "house.fill", tint: Palette.moss,
                  details: "Stadtbezirk 12 of Munich.",
                  members: 699, latitude: 48.1975, longitude: 11.6075, radiusMeters: 1800, distanceKm: 0.2,
                  impact: ""),
        Community(id: "bogenhausen", name: "Bogenhausen", kind: .neighborhood, symbol: "house.fill", tint: Palette.sky,
                  details: "Stadtbezirk 13 of Munich.",
                  members: 399, latitude: 48.1594, longitude: 11.6467, radiusMeters: 1800, distanceKm: 4.9,
                  impact: ""),
        Community(id: "bergamlaim", name: "Berg am Laim", kind: .neighborhood, symbol: "house.fill", tint: Palette.plum,
                  details: "Stadtbezirk 14 of Munich.",
                  members: 218, latitude: 48.1270, longitude: 11.6313, radiusMeters: 1800, distanceKm: 7.8,
                  impact: ""),
        Community(id: "trudering", name: "Trudering-Riem", kind: .neighborhood, symbol: "house.fill", tint: Palette.sun,
                  details: "Stadtbezirk 15 of Munich.",
                  members: 268, latitude: 48.1234, longitude: 11.6897, radiusMeters: 1800, distanceKm: 10.0,
                  impact: ""),
        Community(id: "perlach", name: "Ramersdorf-Perlach", kind: .neighborhood, symbol: "house.fill", tint: Palette.terracotta,
                  details: "Stadtbezirk 16 of Munich.",
                  members: 624, latitude: 48.0979, longitude: 11.6474, radiusMeters: 1800, distanceKm: 11.3,
                  impact: ""),
        Community(id: "obergiesing", name: "Obergiesing-Fasangarten", kind: .neighborhood, symbol: "house.fill", tint: Palette.moss,
                  details: "Stadtbezirk 17 of Munich.",
                  members: 608, latitude: 48.0990, longitude: 11.5938, radiusMeters: 1800, distanceKm: 10.9,
                  impact: ""),
        Community(id: "untergiesing", name: "Untergiesing-Harlaching", kind: .neighborhood, symbol: "house.fill", tint: Palette.sky,
                  details: "Stadtbezirk 18 of Munich.",
                  members: 251, latitude: 48.0941, longitude: 11.5618, radiusMeters: 1800, distanceKm: 11.9,
                  impact: ""),
        Community(id: "thalkirchen", name: "Thalkirchen-Obersendling-Forstenried-Fürstenried-Solln", kind: .neighborhood, symbol: "house.fill", tint: Palette.plum,
                  details: "Stadtbezirk 19 of Munich.",
                  members: 426, latitude: 48.0870, longitude: 11.5135, radiusMeters: 1800, distanceKm: 14.1,
                  impact: ""),
        Community(id: "hadern", name: "Hadern", kind: .neighborhood, symbol: "house.fill", tint: Palette.sun,
                  details: "Stadtbezirk 20 of Munich.",
                  members: 272, latitude: 48.1133, longitude: 11.4787, radiusMeters: 1800, distanceKm: 13.4,
                  impact: ""),
        Community(id: "pasing", name: "Pasing-Obermenzing", kind: .neighborhood, symbol: "house.fill", tint: Palette.terracotta,
                  details: "Stadtbezirk 21 of Munich.",
                  members: 744, latitude: 48.1527, longitude: 11.4647, radiusMeters: 1800, distanceKm: 11.8,
                  impact: ""),
        Community(id: "aubing", name: "Aubing-Lochhausen-Langwied", kind: .neighborhood, symbol: "house.fill", tint: Palette.moss,
                  details: "Stadtbezirk 22 of Munich.",
                  members: 614, latitude: 48.1648, longitude: 11.4049, radiusMeters: 1800, distanceKm: 15.6,
                  impact: ""),
        Community(id: "allach", name: "Allach-Untermenzing", kind: .neighborhood, symbol: "house.fill", tint: Palette.sky,
                  details: "Stadtbezirk 23 of Munich.",
                  members: 240, latitude: 48.1932, longitude: 11.4640, radiusMeters: 1800, distanceKm: 10.8,
                  impact: ""),
        Community(id: "feldmoching", name: "Feldmoching-Hasenbergl", kind: .neighborhood, symbol: "house.fill", tint: Palette.plum,
                  details: "Stadtbezirk 24 of Munich.",
                  members: 759, latitude: 48.2226, longitude: 11.5178, radiusMeters: 1800, distanceKm: 7.4,
                  impact: ""),
        Community(id: "laim", name: "Laim", kind: .neighborhood, symbol: "house.fill", tint: Palette.sun,
                  details: "Stadtbezirk 25 of Munich.",
                  members: 306, latitude: 48.1373, longitude: 11.5047, radiusMeters: 1800, distanceKm: 10.2,
                  impact: ""),
        Community(id: "bikes", name: "Bike Repair Munich", kind: .interest, symbol: "wrench.and.screwdriver.fill", tint: Palette.plum,
                  details: "Learn to fix your bike and help others do the same.",
                  members: 702, latitude: 48.140, longitude: 11.560, radiusMeters: 6000, distanceKm: 2.8,
                  impact: "260 bikes back on the road"),
        Community(id: "garden", name: "Urban Gardening", kind: .interest, symbol: "leaf.fill", tint: Palette.moss,
                  details: "Community gardens, seed swaps and balcony tips.",
                  members: 530, latitude: 48.145, longitude: 11.600, radiusMeters: 6500, distanceKm: 1.9,
                  impact: "1,200 plants grown"),
        Community(id: "plasticfree", name: "Plastic-Free Munich", kind: .interest, symbol: "drop.fill", tint: Palette.sky,
                  details: "Tips, refill stations and clean-ups across the city.",
                  members: 910, latitude: 48.135, longitude: 11.580, radiusMeters: 8000, distanceKm: 2.4,
                  impact: "3,400 bottles avoided"),
        Community(id: "games", name: "Board Game Nights", kind: .interest, symbol: "dice.fill", tint: Palette.terracotta,
                  details: "Cozy evenings, new friends, zero screens.",
                  members: 288, latitude: 48.155, longitude: 11.575, radiusMeters: 5000, distanceKm: 3.0,
                  impact: "74 evenings hosted"),
    ]

    static func tiles(_ type: EventType, count: Int, offset: Int = 0) -> [PhotoTile] {
        let symbols: [String]
        switch type {
        case .cleanup: symbols = ["trash.fill", "leaf.fill", "person.3.fill", "sun.max.fill", "hands.clap.fill"]
        case .sport: symbols = ["figure.run", "sun.horizon.fill", "heart.fill", "drop.fill", "figure.cooldown"]
        case .garden: symbols = ["leaf.fill", "camera.macro", "sun.max.fill", "drop.fill", "person.3.fill"]
        case .repair: symbols = ["wrench.and.screwdriver.fill", "gearshape.fill", "bicycle", "bolt.fill", "person.2.fill"]
        case .social: symbols = ["person.3.fill", "cup.and.saucer.fill", "sun.max.fill", "music.note", "heart.fill"]
        case .cycling: symbols = ["bicycle", "road.lanes", "sun.horizon.fill", "flag.checkered", "person.3.fill"]
        }
        return (0..<count).map { i in
            PhotoTile(symbol: symbols[(i + offset) % symbols.count], gradientIndex: i + offset + EventType.allCases.firstIndex(of: type)!, imageName: type.photoName(i + offset))
        }
    }

    static var events: [Event] {
        [
            Event(id: "e1", title: "Clean-up at Fröttmaninger Heide",
                  details: "Gloves and bags provided. We'll sweep the paths around the heath, sort what we find and finish with coffee and cake at the viewpoint. Families and kids welcome!",
                  communityID: "freimann", organizerID: "anna", date: day(3, 10), place: "Fröttmaninger Heide, main entrance",
                  latitude: 48.2105, longitude: 11.6020, type: .cleanup, attendeeIDs: ["anna", "tobi", "lena"], chatID: "chat-e1"),
            Event(id: "e2", title: "Sunrise 8K along the Isar",
                  details: "Easy-paced 8 km from Flaucher to the Deutsches Museum and back. Everyone gets a croissant at the end. Pace: about 6:00 min/km.",
                  communityID: "running", organizerID: "jonas", date: day(2, 7), place: "Flaucher, Isarbrücke",
                  latitude: 48.1073, longitude: 11.5580, type: .sport, attendeeIDs: ["jonas", "mira", "david", "me"], chatID: "chat-e2"),
            Event(id: "e3", title: "Community garden planting day",
                  details: "We're planting herbs, tomatoes and sunflowers in the new raised beds. Bring a watering can if you have one. Seeds, soil and snacks are on us.",
                  communityID: "freimann", organizerID: "me", date: day(6, 14), place: "Gemeinschaftsgarten Ackermannbogen",
                  latitude: 48.1745, longitude: 11.5555, type: .garden, attendeeIDs: ["me", "sofia", "emma", "murat"], chatID: "chat-e3"),
            Event(id: "e4", title: "Repair Café: bring your broken things",
                  details: "Toasters, bikes, lamps, jeans: volunteers help you fix it instead of tossing it. Tea and waffles for everyone.",
                  communityID: "munich", organizerID: "hannes", date: day(9, 15), place: "Nachbarschaftstreff Giesing",
                  latitude: 48.1180, longitude: 11.5800, type: .repair, attendeeIDs: ["hannes", "tobi", "emma", "david", "mira"], chatID: "chat-e4"),
            Event(id: "e5", title: "Critical Mass Ride",
                  details: "Monthly ride through the city center. Lights on, good mood on. We meet at Marienplatz and roll out at 18:30.",
                  communityID: "munich", organizerID: "david", date: day(5, 18), place: "Marienplatz",
                  latitude: 48.1374, longitude: 11.5755, type: .cycling, attendeeIDs: ["david", "jonas", "lena", "sofia", "tobi", "murat"], chatID: "chat-e5"),
            Event(id: "e6", title: "Neighbors' summer picnic",
                  details: "Bring a blanket and something to share. We'll have games for kids and a small swap table for books and plants.",
                  communityID: "freimann", organizerID: "sofia", date: day(12, 16), place: "Park am Ackermannbogen",
                  latitude: 48.1722, longitude: 11.5590, type: .social, attendeeIDs: ["sofia", "anna", "emma"], chatID: "chat-e6"),
            // Past, posted
            Event(id: "c1", title: "Isar riverbank clean-up",
                  details: "A sunny Saturday on the Isar with 31 volunteers.", communityID: "munich", organizerID: "anna", date: day(-2, 10),
                  place: "Isar, Wittelsbacherbrücke", latitude: 48.1260, longitude: 11.5640, type: .cleanup,
                  attendeeIDs: ["anna", "me", "tobi", "lena", "murat", "sofia", "jonas"], status: .completed, posted: true,
                  postedAt: minutesAgo(180), photos: tiles(.cleanup, count: 5), impact: "14 bags of litter · 23 kg",
                  caption: "31 neighbors, 14 full bags and one very proud dog. Thank you all! 🌱", story: "We met at the Wittelsbacherbrücke at ten, handed out gloves and bags and split into five groups along the riverbank. By noon we had cleared almost two kilometers of shoreline, from cigarette butts and bottle caps to a whole bicycle wheel and one very surprised shopping cart.\n\nThe city's waste service picked up the full bags in the afternoon, and a local bakery kept us going with pretzels. Many neighbors told us they had never met before, and several already signed up for the next clean-up in spring. Thank you to everyone who came, and to the families who brought their kids along!",
                  reactions: [.party: 26, .heart: 17, .wow: 5], chatID: "chat-c1"),
            Event(id: "c2", title: "Saturday long run: 15K",
                  details: "Long run through Englischer Garten.", communityID: "running", organizerID: "jonas", date: day(-4, 8),
                  place: "Chinesischer Turm", latitude: 48.1523, longitude: 11.5922, type: .sport,
                  attendeeIDs: ["jonas", "me", "mira", "david"], status: .completed, posted: true,
                  postedAt: minutesAgo(60 * 30), photos: tiles(.sport, count: 3), impact: "42 runners · 630 km together",
                  caption: "Perfect weather and 42 happy legs. Same time next week?", story: "Forty-two runners, one long loop through the Englischer Garten, and not a single cloud. We started at the Chinese Tower, followed the Eisbach to the north end of the park and came back along the Isar, with a coffee stop at the Kleinhesseloher See.\n\nThree people ran their first 15K today, and the 6:30 group stayed together the whole way. Next week we try the same route in reverse. Bring a friend, everyone is welcome.",
                  reactions: [.party: 40, .heart: 25, .wow: 8], chatID: "chat-c2"),
            Event(id: "c3", title: "Tree planting in Freimann",
                  details: "Twelve young trees planted along the Mittlerer Ring.", communityID: "freimann", organizerID: "anna", date: day(-8, 11),
                  place: "Freimann, Parkstraße", latitude: 48.1990, longitude: 11.6080, type: .garden,
                  attendeeIDs: ["anna", "sofia", "emma", "tobi"], status: .completed, posted: true,
                  postedAt: minutesAgo(60 * 24 * 7), photos: tiles(.garden, count: 4, offset: 1), impact: "12 saplings planted",
                  caption: "Twelve new trees for the neighborhood. We'll water them in turns, sign up in the group!", story: "Twelve young trees, a handful of spades and a lot of mud. With the help of the district garden office we planted linden, maple and hornbeam along Parkstraße, where the old trees had to be cut after the storm last year.\n\nEvery tree has a small tag with the name of a neighbor who looks after it. We water them in turns during the summer, and the schedule is in the group chat. Next up: a small wildflower strip between the trees.",
                  reactions: [.party: 50, .heart: 30, .wow: 11], chatID: "chat-c3"),
            // Past, not yet posted (organizer: me)
            Event(id: "c4", title: "Neighborhood flea market",
                  details: "Courtyard flea market with more than 20 tables.", communityID: "freimann", organizerID: "me", date: day(-1, 11),
                  place: "Innenhof Ackermannbogen", latitude: 48.1730, longitude: 11.5570, type: .social,
                  attendeeIDs: ["me", "emma", "murat", "lena", "sofia"], status: .completed, posted: false,
                  photos: tiles(.social, count: 2, offset: 2), impact: "", chatID: "chat-c4"),
        ]
    }

    static let skills: [SkillRequest] = [
        SkillRequest(id: "s1", title: "Help setting up my new laptop", details: "Need a hand with email, backups and printer setup. About an hour, I'll make tea!",
                     category: .tech, requesterID: "lena", communityID: "freimann", when: "Sat afternoon", helperIDs: ["tobi"], needed: 1, chatID: "chat-s1"),
        SkillRequest(id: "s2", title: "German conversation partner", details: "I moved here recently and would love to practice casual German over coffee once a week.",
                     category: .language, requesterID: "emma", communityID: "munich", when: "Weekly, flexible", helperIDs: [], needed: 1, chatID: "chat-s2"),
        SkillRequest(id: "s3", title: "Carrying a sofa to the 3rd floor", details: "No elevator, 2 people are not enough. Pizza after!",
                     category: .moving, requesterID: "david", communityID: "freimann", when: "Sun 11:00", helperIDs: ["jonas", "mira"], needed: 3, chatID: "chat-s3"),
        SkillRequest(id: "s4", title: "Bike won't shift gears", details: "Rear derailleur seems stuck. I have tools but no idea what I'm doing.",
                     category: .repair, requesterID: "mira", communityID: "munich", when: "Any evening", helperIDs: [], needed: 1, chatID: "chat-s4"),
        SkillRequest(id: "s5", title: "Plant sitter for two weeks", details: "Watering about 20 plants and a balcony of herbs while I'm away. Key is with a neighbor.",
                     category: .garden, requesterID: "me", communityID: "freimann", when: "Aug 4–18", helperIDs: ["sofia"], needed: 1, chatID: "chat-s5"),
        SkillRequest(id: "s6", title: "Dog walk for an elderly neighbor", details: "Mrs. Lindner has a small, very friendly terrier and could use a walk on weekdays around noon.",
                     category: .care, requesterID: "anna", communityID: "freimann", when: "Weekdays, noon", helperIDs: ["lena", "murat"], needed: 3, chatID: "chat-s6"),
        SkillRequest(id: "s7", title: "Maths tutoring, grade 8", details: "Looking for someone patient to explain fractions and equations. Mostly confidence-building.",
                     category: .learning, requesterID: "sofia", communityID: "munich", when: "Tue / Thu", helperIDs: [], needed: 1, chatID: "chat-s7"),
    ]

    static let resources: [ResourceItem] = [
        ResourceItem(id: "r1", title: "24\" Dell monitor", details: "Works perfectly, just upgraded. HDMI and DisplayPort cables included.", category: .electronics,
                     ownerID: "tobi", communityID: "freimann", place: "Freimann, near U-Bahn", distance: "0.4 km", postedAgo: "2h ago"),
        ResourceItem(id: "r2", title: "Kids' bike, 16 inch", details: "Blue, training wheels included. Outgrown by my daughter, needs a new owner.", category: .bikes,
                     ownerID: "anna", communityID: "freimann", place: "Ackermannbogen", distance: "1.1 km", postedAgo: "Yesterday"),
        ResourceItem(id: "r3", title: "Apples from my tree", details: "Way too many! Come with a bag or basket and pick as many as you like.", category: .food,
                     ownerID: "sofia", communityID: "freimann", place: "Freimann, Garden", distance: "0.8 km", postedAgo: "3h ago"),
        ResourceItem(id: "r4", title: "Bookshelf (white)", details: "Solid shelf, 80 × 200 cm. You'd need to pick it up and carry it down two floors.", category: .furniture,
                     ownerID: "emma", communityID: "munich", place: "Schwabing", distance: "3.2 km", postedAgo: "2 days ago"),
        ResourceItem(id: "r5", title: "20 moving boxes", details: "Sturdy boxes, used once. Great for your next move. Free to a good home.", category: .other,
                     ownerID: "david", communityID: "freimann", place: "Freimann, Hochstraße", distance: "0.6 km", postedAgo: "5h ago"),
        ResourceItem(id: "r6", title: "Garden tool set", details: "Spade, rake, hand trowel and gloves. Lightly used, still sharp.", category: .garden,
                     ownerID: "murat", communityID: "munich", place: "Milbertshofen", distance: "2.0 km", postedAgo: "Today"),
        ResourceItem(id: "r7", title: "Tomatoes & fresh herbs", details: "Homegrown on the balcony: cherry tomatoes, basil, mint. Ring the bell!", category: .food,
                     ownerID: "me", communityID: "freimann", place: "Freimann, Mitterfeldstraße", distance: "0.1 km", postedAgo: "1h ago"),
        ResourceItem(id: "r8", title: "Paperbacks (German & English)", details: "About 30 novels and a few cookbooks. Take what you like, leave the rest.", category: .books,
                     ownerID: "lena", communityID: "freimann", place: "Freimann", distance: "0.5 km", postedAgo: "4 days ago"),
        ResourceItem(id: "r9", title: "Road bike, 56 cm", details: "Needs new brake pads, otherwise in good shape. Great project for the Bike Repair crowd!", category: .bikes,
                     ownerID: "jonas", communityID: "munich", place: "Haidhausen", distance: "4.4 km", postedAgo: "Today"),
    ]

    static func msg(_ s: String, _ t: String, _ minsAgo: Int) -> Message {
        Message(senderID: s, text: t, date: minutesAgo(minsAgo))
    }

    static var chats: [Chat] {
        func eventChat(_ id: String, _ title: String, _ comm: String, _ type: EventType, _ members: [String], _ msgs: [Message], unread: Int = 0) -> Chat {
            Chat(id: id, title: title, subtitle: "Event chat", kind: .event, communityID: comm, memberIDs: members,
                 messages: msgs, unread: unread, symbol: type.symbol, tint: type.gradient.0)
        }
        func skillChat(_ id: String, _ title: String, _ comm: String, _ members: [String], _ msgs: [Message], unread: Int = 0) -> Chat {
            Chat(id: id, title: title, subtitle: "Help group", kind: .skill, communityID: comm, memberIDs: members,
                 messages: msgs, unread: unread, symbol: "hand.raised.fill", tint: Palette.plum)
        }
        return [
            eventChat("chat-e1", "Clean-up at Fröttmaninger Heide", "freimann", .cleanup, ["anna", "tobi", "lena"], [
                msg("anna", "Hi all! Meeting at the main entrance at 10. Gloves and bags are on me.", 600),
                msg("tobi", "I'll bring a cargo bike for the full bags.", 420),
                msg("lena", "Amazing, see you there 🙌", 380),
            ], unread: 2),
            eventChat("chat-e2", "Sunrise 8K along the Isar", "running", .sport, ["jonas", "mira", "david", "me"], [
                msg("jonas", "Forecast looks great: 11°C and dry.", 300),
                msg("mira", "Is there still room at the 6:00 pace group?", 240),
                msg("jonas", "Sure, we'll split in two groups.", 200),
            ], unread: 1),
            eventChat("chat-e3", "Community garden planting day", "freimann", .garden, ["me", "sofia", "emma", "murat"], [
                msg("me", "I'll pick up the seeds on Friday. Who can bring watering cans?", 1500),
                msg("sofia", "I have two big ones!", 1400),
                msg("emma", "I'll bring snacks and my kids 😄", 1300),
            ]),
            eventChat("chat-e4", "Repair Café", "munich", .repair, ["hannes", "tobi", "emma", "david", "mira"], [
                msg("hannes", "We still need two volunteers for electronics!", 2200),
            ]),
            eventChat("chat-e5", "Critical Mass Ride", "munich", .cycling, ["david", "jonas", "lena", "sofia", "tobi", "murat"], [
                msg("david", "Lights on, bells ready.", 800),
            ]),
            eventChat("chat-e6", "Neighbors' summer picnic", "freimann", .social, ["sofia", "anna", "emma"], [
                msg("sofia", "Who brings what? I'll do potato salad.", 5000),
            ]),
            eventChat("chat-c1", "Isar riverbank clean-up", "munich", .cleanup, ["anna", "me", "tobi", "lena", "murat", "sofia", "jonas"], [
                msg("anna", "Thank you all! We collected 14 bags 🎉", 2800),
            ]),
            eventChat("chat-c2", "Saturday long run: 15K", "running", .sport, ["jonas", "me", "mira", "david"], [msg("jonas", "Great run, everyone!", 5700)]),
            eventChat("chat-c3", "Tree planting in Freimann", "freimann", .garden, ["anna", "sofia", "emma", "tobi"], [msg("anna", "Watering schedule is in the pinned note.", 9000)]),
            eventChat("chat-c4", "Neighborhood flea market", "freimann", .social, ["me", "emma", "murat", "lena", "sofia"], [
                msg("emma", "That was so much fun! Can we do it again in autumn?", 1100),
                msg("me", "Absolutely, I'll post photos tonight.", 1000),
            ], unread: 3),
            skillChat("chat-s1", "Laptop setup for Lena", "freimann", ["lena", "tobi"], [
                msg("tobi", "Happy to help! Saturday at 3?", 700),
                msg("lena", "Perfect, thank you so much!", 650),
            ], unread: 1),
            skillChat("chat-s2", "German conversation", "munich", ["emma"], [msg("emma", "Looking forward to meeting someone!", 5000)]),
            skillChat("chat-s3", "Sofa carry team", "freimann", ["david", "jonas", "mira"], [msg("david", "We need one more person, then we're set.", 400)]),
            skillChat("chat-s4", "Bike gears with Mira", "munich", ["mira"], [msg("mira", "Thanks for reading, anyone around Wed?", 3000)]),
            skillChat("chat-s5", "Plant sitting", "freimann", ["me", "sofia"], [
                msg("sofia", "I'm in! Which balcony plants need the most water?", 2000),
                msg("me", "The basil is a drama queen 🌿", 1900),
            ]),
            skillChat("chat-s6", "Walks for Mrs. Lindner", "freimann", ["anna", "lena", "murat"], [msg("anna", "Schedule is in the doc. Thank you!", 1200)]),
            skillChat("chat-s7", "Maths tutoring", "munich", ["sofia"], [msg("sofia", "Thanks for reaching out soon!", 6000)]),
        ]
    }
}
