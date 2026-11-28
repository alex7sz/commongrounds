import SwiftUI

struct NewsfeedView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Newsfeed", systemImage: "hammer", description: Text("Coming soon."))
                .navigationTitle("Newsfeed")
        }
    }
}
