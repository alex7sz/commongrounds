import SwiftUI

/// Admin hub for one community: edit details and location, see and manage members.
struct ManageCommunityView: View {
    let communityID: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false

    var body: some View {
        NavigationStack {
            if let c = store.community(communityID) {
                ScrollView {
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            CommunityAvatar(community: c, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.app(20, .bold))
                                Text("\(c.members.formatted()) members").font(.app(13)).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                        }
                        row("Edit name, description & location", "pencil") { showEdit = true }
                        NavigationLink {
                            MembersView(communityID: c.id)
                        } label: {
                            rowLabel("Members", "person.2.fill")
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }
                .background(Palette.cream)
                .navigationTitle("Manage").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(isPresented: $showEdit) {
                    CreateCommunityView(editing: c, onDeleted: { dismiss() })
                }
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(title, symbol) }.buttonStyle(.plain)
    }

    private func rowLabel(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 28)
            Text(title).font(.app(16, .semibold)).foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .padding(14).card()
    }
}

/// Member list of a community. Admins can make someone admin, remove admin rights, or remove a member.
struct MembersView: View {
    let communityID: String
    @Environment(Store.self) private var store
    @State private var members: [CommunityMember]?
    @State private var removing: CommunityMember?

    private var isAdmin: Bool { store.community(communityID)?.isAdmin == true }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let members {
                    ForEach(members) { m in memberRow(m) }
                } else {
                    ProgressView().padding(.top, 40)
                }
            }
            .padding(16)
        }
        .background(Palette.cream)
        .navigationTitle("Members").navigationBarTitleDisplayMode(.inline)
        .task { members = await store.members(of: communityID) }
        .confirmationDialog("Remove \(removing?.name ?? "this member")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove from community", role: .destructive) {
                if let m = removing { Task { if await store.removeMember(m.id, from: communityID) { members?.removeAll { $0.id == m.id } } } }
            }
        } message: {
            Text("They can join again later.")
        }
    }

    private func memberRow(_ m: CommunityMember) -> some View {
        HStack(spacing: 12) {
            AvatarView(user: store.user(m.id).name == "Neighbor" ? User(id: m.id, name: m.name, tintIndex: Store.tintIndex(m.id)) : store.user(m.id), size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(m.id == store.meID ? "\(m.name) (you)" : m.name).font(.app(16, .semibold))
                if m.isAdmin { Pill(text: "Admin", symbol: "star.fill") }
            }
            Spacer()
            if isAdmin {
                Menu {
                    if m.isAdmin {
                        Button("Remove admin rights", systemImage: "star.slash") { setAdmin(false, m) }
                    } else {
                        Button("Make admin", systemImage: "star") { setAdmin(true, m) }
                    }
                    if m.id != store.meID {
                        Button("Remove from community", systemImage: "person.badge.minus", role: .destructive) { removing = m }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 22)).foregroundStyle(Palette.muted)
                }
            }
        }
        .padding(12).card()
    }

    private func setAdmin(_ value: Bool, _ m: CommunityMember) {
        Task {
            if await store.setAdmin(value, user: m.id, in: communityID), let i = members?.firstIndex(where: { $0.id == m.id }) {
                members?[i].isAdmin = value
                members?.sort { ($0.isAdmin ? 0 : 1) < ($1.isAdmin ? 0 : 1) }
            }
        }
    }
}
