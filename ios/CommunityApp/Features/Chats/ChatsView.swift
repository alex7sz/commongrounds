import SwiftUI

struct ChatsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Chats", systemImage: "hammer", description: Text("Coming soon."))
                .navigationTitle("Chats")
        }
    }
}
