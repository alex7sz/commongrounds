import SwiftUI

struct SkillsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Skills", systemImage: "hammer", description: Text("Coming soon."))
                .navigationTitle("Skills")
        }
    }
}
