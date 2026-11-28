import SwiftUI

struct EventsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Events", systemImage: "hammer", description: Text("Coming soon."))
                .navigationTitle("Events")
        }
    }
}
