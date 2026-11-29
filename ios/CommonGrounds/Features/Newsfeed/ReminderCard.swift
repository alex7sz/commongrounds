import SwiftUI

/// Newsfeed card of an event whose organizer is calling for more people. Joining is possible right here.
struct ReminderCard: View {
    @Environment(Store.self) private var store
    let eventID: String
    let onOpen: () -> Void

    var body: some View {
        if let e = store.event(eventID) {
            let going = e.attendeeIDs.contains(store.meID)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "megaphone.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(LinearGradient(colors: [e.type.gradient.0, e.type.gradient.1], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headline(e)).font(.app(13, .bold)).foregroundStyle(Palette.primary)
                        Text(store.community(e.communityID)?.name ?? "").font(.app(13)).foregroundStyle(Palette.muted)
                            .opensCommunity(e.communityID)
                    }
                    Spacer(minLength: 0)
                    Text(e.reminderAt?.ago ?? "").font(.app(13)).foregroundStyle(Palette.muted)
                }
                Text(e.title).font(.app(22, .bold)).tracking(-0.4).foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !e.reminderMessage.isEmpty {
                    Text(e.reminderMessage).font(.app(15)).foregroundStyle(Palette.ink.opacity(0.85)).lineSpacing(2)
                }
                VStack(alignment: .leading, spacing: 6) {
                    // A request has no start time.
                    if e.exchange == nil { InfoRow(symbol: "calendar", text: "\(e.date.dayLabel) · \(e.date.timeLabel)") }
                    if e.exchange == nil || e.place != "To be announced" { InfoRow(symbol: "mappin.and.ellipse", text: e.place) }
                }
                if e.organizerID != store.meID {
                    let helping = e.exchange != nil
                    PrimaryButton(title: going ? (helping ? "You're helping" : "You're in") : (helping ? "I can help" : "Join"),
                                  symbol: going ? "checkmark" : "person.badge.plus", filled: !going) {
                        store.toggleAttend(e.id)
                    }
                }
            }
            .padding(12)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .onTapGesture(perform: onOpen)
            .card()
            .padding(.horizontal, 16)
        }
    }

    private func headline(_ e: Event) -> String {
        let who = e.exchange == nil ? ("person", "people") : ("helper", "helpers")
        guard let n = e.spotsLeft else { return "Needs more \(who.1)" }
        return "Needs \(n) more \(n == 1 ? who.0 : who.1)"
    }
}
