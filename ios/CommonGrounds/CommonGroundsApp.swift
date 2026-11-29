import SwiftUI

@main
struct CommonGroundsApp: App {
    @UIApplicationDelegateAdaptor(PushNotificationDelegate.self) private var pushDelegate
    @State private var auth = AuthStore()
    @State private var store = Store()
    private let notificationSettings = NotificationSettings.shared

    init() { AppFonts.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
                .environment(store)
                .environment(notificationSettings)
        }
    }
}

struct RootView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(Store.self) private var store

    private var isSignedIn: Bool { auth.isLoggedIn || store.emailPreviewSession }
    #if DEBUG
    private struct DebugUser: Identifiable { let id: String }
    @State private var debugProfile: DebugUser?
    #endif

    var body: some View {
        @Bindable var store = store
        ZStack {
            if isSignedIn && store.onboardingPending {
                OnboardingView().transition(.opacity)
            } else if isSignedIn {
                VStack(spacing: 0) {
                    TabView(selection: $store.tab) {
                        NewsfeedView().tag(AppTab.feed).toolbar(.hidden, for: .tabBar)
                        EventsView().tag(AppTab.events).toolbar(.hidden, for: .tabBar)
                        ExchangeView().tag(AppTab.exchange).toolbar(.hidden, for: .tabBar)
                        ChatsView().tag(AppTab.messages).toolbar(.hidden, for: .tabBar)
                    }
                    AppTabBar()
                }
                .transition(.opacity)
                .overlay {
                    if store.showProfile {
                        ProfileView().transition(.move(edge: .trailing))
                    }
                }
            } else {
                LoginView().transition(.opacity)
            }

            if let toast = store.toast {
                VStack {
                    Spacer()
                    ToastView(text: toast).padding(.bottom, 100)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: Binding(get: { store.presentedChatID != nil }, set: { if !$0 { store.presentedChatID = nil; store.draftHelpRequestID = nil; store.draftOfferID = nil } })) {
            if let id = store.presentedChatID {
                NavigationStack {
                    ChatView(chatID: id)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button { store.presentedChatID = nil; store.draftHelpRequestID = nil; store.draftOfferID = nil } label: { Image(systemName: "xmark").fontWeight(.semibold) }
                            }
                        }
                }
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $store.showEditProfile) { EditProfileView() }
        #if DEBUG
        // `-openUserProfile <user id>` opens the profile of another person (simulator checks)
        .sheet(item: $debugProfile) { ProfileView(viewing: $0.id) }
        .task {
            guard let id = UserDefaults.standard.string(forKey: "openUserProfile") else { return }
            try? await Task.sleep(for: .seconds(12))
            debugProfile = DebugUser(id: id)
        }
        #endif
        .animation(.spring(duration: 0.35), value: store.toast)
        .animation(.easeInOut(duration: 0.3), value: isSignedIn)
        .animation(.easeInOut(duration: 0.3), value: store.onboardingPending)
        .onChange(of: store.meID) { store.checkOnboardingNeeded() }
        .onChange(of: store.joined) { store.checkOnboardingNeeded() }
        #if DEBUG
        .task {
            // `-forceOnboarding YES` opens the first-run flow right away (simulator / demos).
            // `-mockSession YES` signs into the mock data directly
            if UserDefaults.standard.bool(forKey: "mockSession") { store.emailPreviewSession = true }
            if UserDefaults.standard.bool(forKey: "openProfile") { store.showProfile = true }
            // `-startTab events|exchange|messages` opens that tab
            if let t = UserDefaults.standard.string(forKey: "startTab") {
                // after a `-devLogin` the sign-in resets the tab, so wait for it
                if UserDefaults.standard.string(forKey: "devLogin") != nil { try? await Task.sleep(for: .seconds(4)) }
                store.tab = ["events": .events, "exchange": .exchange, "messages": .messages][t] ?? .feed
            }
            if UserDefaults.standard.bool(forKey: "openEditProfile") { store.showEditProfile = true }
            if UserDefaults.standard.bool(forKey: "forceOnboarding") {
                store.beginOnboarding()
                store.emailPreviewSession = true
            }
        }
        #endif
        #if DEBUG
        // `-devLogin <name>` launch argument: sign in through POST /auth/dev (simulator, agents).
        .task {
            if let name = UserDefaults.standard.string(forKey: "devLogin"), !name.isEmpty {
                do { try await auth.devSignIn(name: name) } catch { store.show("Dev login failed: \(error.localizedDescription)") }
            }
        }
        #endif
        // Signed in: the Store loads from the backend. Signed out or email preview: mock data.
        .task(id: auth.accessToken) {
            if auth.isLoggedIn {
                store.connect(api: auth.api, onUnauthorized: { auth.signOut() })
            } else {
                store.disconnect()
            }
        }
    }
}

/// Opaque tab bar (the system one turns into see-through glass on iOS 26+ and loses contrast over photos).
struct AppTabBar: View {
    @Environment(Store.self) private var store

    private let items: [(AppTab, String, String)] = [
        (.feed, "Feed", "house.fill"),
        (.events, "Events", "calendar"),
        (.exchange, "Exchange", "arrow.left.arrow.right"),
        (.messages, "Chats", "bubble.left.and.bubble.right.fill"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { tab, title, symbol in
                let selected = store.tab == tab
                Button { store.tab = tab } label: {
                    VStack(spacing: 4) {
                        Image(systemName: symbol).font(.system(size: 21, weight: .semibold)).frame(height: 26)
                            .overlay(alignment: .topTrailing) {
                                if tab == .messages, unread > 0 {
                                    Text("\(unread)").font(.app(10, .bold)).foregroundStyle(.white)
                                        .frame(minWidth: 16, minHeight: 16).background(Palette.terracotta, in: Circle())
                                        .offset(x: 10, y: -6)
                                }
                            }
                        Text(title).font(.app(11, .semibold))
                    }
                    .foregroundStyle(selected ? Palette.primary : Palette.muted)
                    .frame(maxWidth: .infinity).padding(.top, 9).padding(.bottom, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .background(Palette.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
    }

    private var unread: Int { store.chats.reduce(0) { $0 + $1.unread } }
}
