import SwiftUI

@main
struct CommunityAppApp: App {
    @State private var auth = AuthStore()

    var body: some Scene {
        WindowGroup {
            RootView().environment(auth)
        }
    }
}

struct RootView: View {
    @Environment(AuthStore.self) private var auth

    var body: some View {
        if auth.isLoggedIn {
            TabView {
                CommunitiesView().tabItem { Label("Communities", systemImage: "person.3") }
                EventsView().tabItem { Label("Events", systemImage: "calendar") }
                NewsfeedView().tabItem { Label("Newsfeed", systemImage: "newspaper") }
                SkillsView().tabItem { Label("Skills", systemImage: "wrench.and.screwdriver") }
                ResourcesView().tabItem { Label("Resources", systemImage: "shippingbox") }
                ChatsView().tabItem { Label("Chats", systemImage: "bubble.left.and.bubble.right") }
            }
        } else {
            LoginView()
        }
    }
}
