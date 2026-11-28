import SwiftUI

struct ResourcesView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Resources", systemImage: "hammer", description: Text("Coming soon."))
                .navigationTitle("Resources")
        }
    }
}
