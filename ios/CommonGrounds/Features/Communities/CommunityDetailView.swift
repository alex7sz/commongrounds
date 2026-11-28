import SwiftUI

/// Compact community destination used when a community chat is opened from its origin card.
struct CommunityDetailView: View {
    @Environment(Store.self) private var store
    let communityID: String

    var body: some View {
        if let community = store.community(communityID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ZStack {
                        if let name = community.imageName {
                            FilledImage(name: name)
                        } else {
                            LinearGradient(colors: [community.tint, community.tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            Image(systemName: community.symbol).font(.system(size: 76, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                        }
                    }
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Pill(text: community.kind.rawValue, symbol: community.symbol, tint: community.tint)
                        Text(community.name).font(.app(26, .heavy)).foregroundStyle(Palette.ink)
                        Text(community.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
                        HStack(spacing: 10) {
                            Label("\(community.members) members", systemImage: "person.2.fill")
                            if !community.impact.isEmpty {
                                Text("·").foregroundStyle(Palette.muted)
                                Text(community.impact)
                            }
                        }
                        .font(.app(13, .semibold)).foregroundStyle(Palette.muted)

                        let events = store.events.filter { $0.communityID == communityID }.prefix(3)
                        if !events.isEmpty {
                            Text("Recent events").font(.app(18, .bold)).foregroundStyle(Palette.ink).padding(.top, 6)
                            ForEach(events) { event in
                                HStack(spacing: 10) {
                                    Image(systemName: event.type.symbol).foregroundStyle(event.type.gradient.0)
                                        .frame(width: 32, height: 32).background(event.type.gradient.0.opacity(0.12), in: Circle())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(event.title).font(.app(14, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                                        Text(event.date.dayLabel).font(.app(12)).foregroundStyle(Palette.muted)
                                    }
                                    Spacer()
                                }
                                .padding(10).card(radius: 14)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 28)
            }
            .background(Palette.cream)
            .navigationTitle(community.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
