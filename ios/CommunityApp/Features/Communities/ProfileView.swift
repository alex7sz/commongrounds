import SwiftUI
import MapKit

// MARK: - Profile

struct ProfileView: View {
    @Environment(Store.self) private var store
    @Environment(AuthStore.self) private var auth
    @Environment(NotificationSettings.self) private var notificationSettings
    @Environment(\.dismiss) private var dismiss
    @State private var managing: Community?

    private var eventsJoined: Int { store.events.filter { $0.attendeeIDs.contains(store.meID) }.count }
    private var helped: Int { store.skills.filter { $0.helperIDs.contains(store.meID) }.count }
    private var shared: Int { store.resources.filter { $0.ownerID == store.meID }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        AvatarView(user: store.me, size: 84)
                        Text(store.me.name).font(.app(24, .bold))
                        Text("Neighbor in Freimann · since March").font(.app(14)).foregroundStyle(Palette.muted)
                    }
                    HStack(spacing: 10) {
                        stat("\(eventsJoined)", "events", "calendar", Palette.primary)
                        stat("\(helped)", "helped", "magnifyingglass", Palette.plum)
                        stat("\(shared)", "offered", "gift.fill", Palette.terracotta)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOUR IMPACT").font(.app(12, .bold)).foregroundStyle(Palette.muted)
                        HStack(spacing: 10) {
                            Pill(text: "23 kg litter collected", symbol: "trash.fill")
                            Pill(text: "38 km run", symbol: "figure.run", tint: Palette.sky)
                        }
                        Pill(text: "3 items kept out of the bin", symbol: "arrow.3.trianglepath", tint: Palette.terracotta)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("NOTIFICATIONS").font(.app(12, .bold)).foregroundStyle(Palette.muted)
                        Toggle(isOn: Binding(get: { notificationSettings.chatNotificationsEnabled }, set: { enabled in
                            notificationSettings.setChatNotificationsEnabled(enabled)
                        })) {
                            Label("New chat messages", systemImage: "bell.fill")
                                .font(.app(16, .semibold))
                        }
                        .tint(Palette.primary)
                        Text("Choose whether Common Ground can alert you about incoming chat messages.")
                            .font(.app(12)).foregroundStyle(Palette.muted)
                    }
                    .padding(14).card()

                    VStack(alignment: .leading, spacing: 10) {
                        Text("MY COMMUNITIES").font(.app(12, .bold)).foregroundStyle(Palette.muted)
                        ForEach(store.joinedCommunities) { c in
                            HStack(spacing: 12) {
                                CommunityAvatar(community: c, size: 38)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.name).font(.app(16, .semibold))
                                    Text("\(c.members.formatted()) members").font(.app(12)).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                if c.isAdmin {
                                    Button("Manage") { managing = c }
                                        .font(.app(13, .semibold)).foregroundStyle(Palette.primary).padding(.trailing, 6)
                                }
                                Button("Leave") { store.toggleCommunity(c.id) }
                                    .font(.app(13, .semibold)).foregroundStyle(Palette.terracotta)
                            }
                            .padding(12).card()
                        }
                    }
                    Button("Sign out") { dismiss(); store.emailPreviewSession = false; auth.signOut() }
                        .font(.app(16, .semibold)).foregroundStyle(Palette.terracotta).padding(.top, 8)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Profile").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $managing) { ManageCommunityView(communityID: $0.id) }
        }
    }

    private func stat(_ value: String, _ label: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(value).font(.app(24, .bold))
            Text(label).font(.app(12)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14).card()
    }
}
