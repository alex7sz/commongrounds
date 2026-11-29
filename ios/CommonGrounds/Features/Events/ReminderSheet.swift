import SwiftUI

/// The organizer calls for more people: the event shows up as a card in the newsfeed of the whole community.
struct ReminderSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let event: Event
    @State private var message = ""

    private let limit = 280

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(summary).font(.app(15)).foregroundStyle(Palette.muted)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Message (optional)").font(.app(13, .bold)).foregroundStyle(Palette.ink)
                        TextField("Why should people join?", text: $message, axis: .vertical)
                            .lineLimit(3...6).fieldStyle()
                            .onChange(of: message) { if message.count > limit { message = String(message.prefix(limit)) } }
                        Text("\(message.count)/\(limit) · You can send one reminder per day")
                            .font(.app(12)).foregroundStyle(Palette.muted)
                    }
                    PrimaryButton(title: "Send to community", symbol: "megaphone.fill") {
                        store.sendReminder(event.id, message: message)
                        dismiss()
                    }
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Call for people").navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseToolbarButton { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private var summary: String {
        if event.exchange != nil {
            let left = event.spotsLeft.map { "\($0) more \($0 == 1 ? "helper is" : "helpers are") still needed." } ?? "Anyone can still help."
            return "Everyone in the community sees a card in the newsfeed until the request is covered or closed. \(left)"
        }
        let spots = event.spotsLeft.map { "\($0) \($0 == 1 ? "place is" : "places are") still free." } ?? "Anyone can still join."
        return "Everyone in the community sees a card in the newsfeed until the event is full or starts. \(spots)"
    }
}
