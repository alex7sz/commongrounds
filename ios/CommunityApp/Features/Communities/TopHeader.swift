import SwiftUI
import MapKit

// MARK: - Top header + multi-select community bar

struct TopHeader: View {
    @Environment(Store.self) private var store
    @State private var showProfile = false
    @State private var showFinder = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                HStack(alignment: .center, spacing: 8) {
                    Image("LogoMark").resizable().scaledToFit().frame(width: 26, height: 26)
                    Text("common ground").font(.app(22, .bold)).tracking(-0.6).foregroundStyle(Palette.ink)
                        .baselineOffset(1.5)
                }
                HStack {
                    Spacer()
                    Button { showProfile = true } label: { AvatarView(user: store.me, size: 36) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)

            communityBar
        }
        .padding(.top, 4).padding(.bottom, 10)
        .background {
            Palette.surface
                .shadow(color: .black.opacity(0.10), radius: 8, y: 4)
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        #if DEBUG
        .task { if UserDefaults.standard.bool(forKey: "openProfile") { showProfile = true } }
        #endif
        .navigationDestination(isPresented: $showProfile) { ProfileView() }
        .sheet(isPresented: $showFinder) { CommunityFinderView() }
    }

    /// Filter chips: nothing picked = everything; pick one or more to narrow down; × clears.
    private var communityBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if store.hasSelection {
                        Button { withAnimation(.snappy) { store.clearSelection() } } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.ink)
                                .frame(width: 36, height: 36).background(Palette.sand, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                    }
                    ForEach(store.joinedCommunities) { c in
                        tab(c.name, selected: store.selected.contains(c.id)) {
                            withAnimation(.snappy) { store.tapCommunity(c.id) }
                        }
                    }
                }
                .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 2)
            }
            // Pinned on the right, stays visible while the tabs scroll.
            Button { showFinder = true } label: {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.ink)
                    .frame(width: 36, height: 36).background(Palette.sand, in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 8).padding(.trailing, 16)
            .background(Palette.surface)
            .overlay(alignment: .leading) {
                LinearGradient(colors: [Palette.surface.opacity(0), Palette.surface], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 24).offset(x: -24).allowsHitTesting(false)
            }
        }
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.app(15, .semibold))
                .foregroundStyle(selected ? Palette.cream : Palette.muted)
                .padding(.horizontal, 16).frame(height: 36)
                .background(selected ? Palette.ink : Color.clear, in: Capsule())
                .overlay(Capsule().stroke(selected ? Color.clear : Palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
