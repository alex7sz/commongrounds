import SwiftUI
import MapKit

// MARK: - Profile

struct ProfileView: View {
    @Environment(Store.self) private var store
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var showFinder = false

    private var eventsJoined: Int { store.events.filter { $0.attendeeIDs.contains(store.meID) }.count }
    private var helped: Int { store.skills.filter { $0.helperIDs.contains(store.meID) }.count }
    private var requests: Int { store.skills.filter { $0.requesterID == store.meID }.count }
    private var offered: Int { store.resources.filter { $0.ownerID == store.meID }.count }

    /// "Neighbor in Freimann": the first neighborhood (else city) the user belongs to.
    private var home: String {
        let mine = store.joinedCommunities
        return (mine.first { $0.kind == .neighborhood } ?? mine.first { $0.kind == .city })?.name ?? "your area"
    }

    var body: some View {
        ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 26) {
                        HStack(spacing: 10) {
                            stat(eventsJoined, "Events", "calendar", Palette.primary)
                            stat(helped, "Helped", "heart.fill", Color(hex: 0xC9596B))
                            stat(offered, "Offered", "gift.fill", Palette.terracotta)
                        }

                        section("Your impact") {
                            HStack(spacing: 10) {
                                impact("23", "kg litter", "trash.fill", Palette.primary)
                                impact("38", "km run", "figure.run", Palette.sky)
                                impact("3", "items saved", "arrow.3.trianglepath", Palette.terracotta)
                            }
                        }

                        section("Your activity") {
                            VStack(spacing: 0) {
                                linkRow("calendar", Palette.primary, "Events I'm going to", eventsJoined, tab: .events)
                                divider
                                linkRow("magnifyingglass", Palette.plum, "My requests", requests, tab: .skills)
                                divider
                                linkRow("gift.fill", Palette.terracotta, "My offers", offered, tab: .resources)
                            }
                            .card()
                        }

                        section("Your communities") {
                            VStack(spacing: 10) {
                                ForEach(store.joinedCommunities) { c in communityRow(c) }
                                Button { showFinder = true } label: {
                                    Label("Find more communities", systemImage: "plus.circle.fill")
                                        .font(.app(15, .semibold)).foregroundStyle(Palette.primary)
                                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                                        .background(Palette.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Button {
                            dismiss(); store.emailPreviewSession = false; auth.signOut()
                        } label: {
                            Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                                .font(.app(15, .semibold)).foregroundStyle(Palette.terracotta)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 30)
                }
            }
            .background(Palette.cream)
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showFinder) { CommunityFinderView() }
    }

    // MARK: Pieces

    private var hero: some View {
        VStack(spacing: 10) {
            AvatarView(user: store.me, size: 92)
                .overlay(Circle().stroke(Palette.cream, lineWidth: 4))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            Text(store.me.name).font(.app(26, .heavy)).tracking(-0.5).foregroundStyle(Palette.ink)
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse").font(.system(size: 12, weight: .semibold))
                Text("Neighbor in \(home) · since March").font(.app(14))
            }
            .foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 4)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.app(20, .bold)).foregroundStyle(Palette.ink)
            content()
        }
    }

    private func stat(_ value: Int, _ label: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 38, height: 38).background(tint.opacity(0.14), in: Circle())
            Text("\(value)").font(.app(26, .heavy)).foregroundStyle(Palette.ink)
            Text(label).font(.app(12, .semibold)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 16).card()
    }

    private func impact(_ value: String, _ label: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(tint.gradient, in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.app(28, .heavy)).foregroundStyle(Palette.ink)
                Text(label).font(.app(12, .semibold)).foregroundStyle(Palette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var divider: some View { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 62) }

    private func linkRow(_ symbol: String, _ tint: Color, _ title: String, _ count: Int, tab: AppTab) -> some View {
        Button { dismiss(); store.tab = tab } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
                    .frame(width: 36, height: 36).background(tint.opacity(0.14), in: Circle())
                Text(title).font(.app(16, .semibold)).foregroundStyle(Palette.ink)
                Spacer()
                Text("\(count)").font(.app(15, .semibold)).foregroundStyle(Palette.muted)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted.opacity(0.6))
            }
            .padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func communityRow(_ c: Community) -> some View {
        HStack(spacing: 12) {
            CommunityAvatar(community: c, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name).font(.app(16, .bold)).foregroundStyle(Palette.ink).lineLimit(1)
                Text("\(c.kind.rawValue) · \(c.members.formatted()) members").font(.app(13)).foregroundStyle(Palette.muted)
            }
            Spacer()
            Menu {
                Button("Leave community", role: .destructive) { store.toggleCommunity(c.id) }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.muted)
                    .frame(width: 36, height: 36).contentShape(Rectangle())
            }
        }
        .padding(12).card()
    }
}
