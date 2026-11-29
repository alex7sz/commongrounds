import SwiftUI
import MapKit
import PhotosUI

// MARK: - Profile (hero card on top, prompt-style sections below)

/// Your own profile, or (with `viewing`) the profile of another person: same page, without the things only you can do.
struct ProfileView: View {
    var viewing: String? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @Environment(AuthStore.self) private var auth
    @Environment(NotificationSettings.self) private var notificationSettings
    @State private var showFinder = false
    @State private var managing: Community?
    @State private var verifyingCharity = false

    private var isMe: Bool { viewing == nil || viewing == store.meID }
    private var uid: String { isMe ? store.meID : (viewing ?? store.meID) }
    private var person: User { isMe ? store.me : store.user(uid) }

    private func close() {
        if isMe { withAnimation(.snappy(duration: 0.3)) { store.showProfile = false } } else { dismiss() }
    }

    private var eventsJoined: Int { store.events.filter { $0.attendeeIDs.contains(uid) }.count }
    private var organized: Int { store.events.filter { $0.organizerID == uid }.count }
    private var posts: Int { store.events.filter { $0.organizerID == uid && $0.posted }.count }
    private var helped: Int { store.wanted.filter { $0.helperIDs.contains(uid) }.count }
    private var requests: Int { store.wanted.filter { $0.requesterID == uid }.count }
    private var offered: Int { store.offers.filter { $0.ownerID == uid }.count }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 26) {
                        identity
                        statStrip
                        if isMe {
                            if !store.bio.isEmpty { aboutSection }
                            communitiesSection
                            activitySection
                            notificationsSection
                            signOut
                        } else {
                            messageButton
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 40)
                }
            }
            .scrollIndicators(.hidden)

            Button { close() } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.ink)
                    .frame(width: 40, height: 40).background(Palette.surface, in: Circle())
                    .overlay(Circle().stroke(Palette.line, lineWidth: 1))
                    .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
            }
            .buttonStyle(.plain).accessibilityLabel("Back")
            .padding(.leading, 16).padding(.top, 6)

            if isMe {
                Button { withAnimation(.snappy(duration: 0.3)) { store.showEditProfile = true } } label: {
                    Image(systemName: "square.and.pencil").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.ink)
                        .frame(width: 40, height: 40).background(Palette.surface, in: Circle())
                        .overlay(Circle().stroke(Palette.line, lineWidth: 1))
                        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                }
                .buttonStyle(.plain).accessibilityLabel("Edit profile")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 16).padding(.top, 6)
            }
        }
        .background(Palette.cream.ignoresSafeArea())
        // a community page's Chat button closes my own profile too, so the chat is visible
        .onChange(of: OpenCommunityPages.shared.closeAllToken) { if isMe { close() } }
        .sheet(isPresented: $showFinder) { CommunityFinderView() }
        .sheet(item: $managing) { ManageCommunityView(communityID: $0.id) }
    }

    // MARK: Header: small round picture, centered (no banner, keeps the page compact)

    private var hero: some View {
        Group {
            if let photo = isMe ? store.profileImage : nil {
                Color.clear.overlay(Image(uiImage: photo).resizable().scaledToFill()).clipShape(Circle())
            } else if let url = person.photoURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Palette.line }
                }
                .clipShape(Circle())
            } else if let photo = person.avatarImage {
                Color.clear.overlay(Image(uiImage: photo).resizable().scaledToFill()).clipShape(Circle())
            } else {
                Text(person.initials).font(.app(50, .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background((isMe ? Palette.primary : person.tint).gradient, in: Circle())
            }
        }
        .frame(width: 144, height: 144)
        .overlay(Circle().stroke(Palette.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 3)
        .padding(.top, 20)   // the circle grows upwards, so the name stays where it was
        .frame(maxWidth: .infinity)
    }

    private var identity: some View {
        VStack(spacing: 8) {
            Text(person.name).font(.screenTitle).foregroundStyle(Palette.ink)
            if isMe, let charity = store.charityProfile { charityBadge(charity) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func charityBadge(_ charity: APICharity) -> some View {
        let status = charity.verificationStatus
        let verified = status == "verified"
        VStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: verified ? "checkmark.seal.fill" : "exclamationmark.shield.fill")
                Text(verified ? "Verified website" : status == "suspended" ? "Badge hidden: under review" : "Not verified yet")
            }
            .font(.app(13, .semibold)).foregroundStyle(verified ? Palette.primary : Palette.terracotta)
            if verified {
                Text("We checked \(charity.websiteHost) belongs to this account. This is not an endorsement.")
                    .font(.app(12)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            } else if status == "pending" {
                Button("Verify your charity") { verifyingCharity = true }
                    .font(.app(13, .semibold)).foregroundStyle(Palette.primary)
            }
        }
        .sheet(isPresented: $verifyingCharity) { CharityVerifyView(charity: charity) }
    }

    // MARK: Sections

    private var statStrip: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            stat(eventsJoined, "Joined events", "calendar")
            stat(organized, "Organized events", "megaphone.fill")
            stat(helped, "Helped", "heart.fill")
            stat(offered, "Offered", "gift.fill")
        }
    }

    private func stat(_ value: Int, _ label: String, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.primary)
                .frame(width: 40, height: 40).background(Palette.primary.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("\(value)").font(.app(26, .heavy)).foregroundStyle(Palette.ink)
                Text(label).font(.app(12, .semibold)).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(14).card(radius: 16)
    }

    private var aboutSection: some View {
        section("About me") {
            Text(store.bio).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading).padding(16).card(radius: 16)
        }
    }

    private var communitiesSection: some View {
        section("My communities") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.joinedCommunities) { c in communityCard(c) }
                    Button { showFinder = true } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 22, weight: .semibold))
                            Text("Find more").font(.app(13, .semibold))
                        }
                        .foregroundStyle(Palette.primary).frame(width: 120, height: 180)
                        .background(Palette.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Palette.primary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    /// Photo-style card, like the pictures on a dating profile.
    private func communityCard(_ c: Community) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let n = c.imageName { FilledImage(name: n) }
            else {
                LinearGradient(colors: [c.tint, c.tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: c.symbol).font(.system(size: 44, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name).font(.app(16, .bold)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading)
                Text(c.kind.rawValue).font(.app(12, .semibold)).foregroundStyle(.white.opacity(0.8))
            }
            .padding(12)
        }
        .frame(width: 140, height: 180)
        .overlay(alignment: .topTrailing) {
            if c.isAdmin {
                Button { managing = c } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink)
                        .frame(width: 30, height: 30).background(Palette.surface, in: Circle())
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                }
                .buttonStyle(.plain).accessibilityLabel("Manage \(c.name)").padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .opensCommunity(c.id)
        .contextMenu {
            if c.isAdmin {
                Button("Manage community", systemImage: "gearshape") { managing = c }
            }
            Button("Leave community", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { store.toggleCommunity(c.id) }
        }
    }

    private var activitySection: some View {
        section("Your activity") {
            VStack(spacing: 0) {
                linkRow("calendar", Palette.primary, "Events I'm going to", eventsJoined, tab: .events)
                divider
                linkRow("megaphone.fill", Palette.sky, "Events I'm planning", organized, tab: .events)
                divider
                linkRow("newspaper.fill", Palette.moss, "My posts", posts, tab: .feed)
                divider
                linkRow("hand.raised.fill", Palette.plum, "I'm seeking", requests, tab: .exchange, scope: 2)
                divider
                linkRow("gift.fill", Palette.terracotta, "My offers", offered, tab: .exchange, scope: 1)
            }
            .card()
        }
    }

    private var notificationsSection: some View {
        section("Notifications") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(get: { notificationSettings.chatNotificationsEnabled },
                                     set: { notificationSettings.setChatNotificationsEnabled($0) })) {
                    Label("New chat messages", systemImage: "bell.fill").font(.app(16, .semibold))
                }
                .tint(Palette.primary)
                Text("Choose whether Common Ground can alert you about incoming chat messages.")
                    .font(.app(12)).foregroundStyle(Palette.muted)
            }
            .padding(16).card(radius: 16)
        }
    }

    private var messageButton: some View {
        PrimaryButton(title: "Message", symbol: "bubble.left.fill") {
            dismiss()
            store.openDirectChat(with: uid)
        }
    }

    private var signOut: some View {
        Button {
            store.showProfile = false; store.emailPreviewSession = false; auth.signOut()
        } label: {
            Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                .font(.app(15, .semibold)).foregroundStyle(Palette.terracotta)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: Helpers

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.sectionTitle).foregroundStyle(Palette.ink)
            content()
        }
    }

    private var divider: some View { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 62) }

    private func linkRow(_ symbol: String, _ tint: Color, _ title: String, _ count: Int, tab: AppTab, scope: Int? = nil) -> some View {
        Button { store.exchangeScope = scope; store.tab = tab; close() } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
                    .frame(width: 36, height: 36).background(tint.opacity(0.14), in: Circle())
                Text(title).font(.app(16, .semibold)).foregroundStyle(Palette.ink)
                Spacer()
                Text("\(count)").font(.app(15, .semibold)).foregroundStyle(Palette.muted)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted.opacity(0.6))
            }
            .padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Wraps its children onto new lines when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += s.width + spacing; rowHeight = max(rowHeight, s.height); maxX = max(maxX, x - spacing)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowHeight = max(rowHeight, s.height)
        }
    }
}

// MARK: - Edit profile (photo, name, about me, interests)

struct EditProfileView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var bio = ""
    @State private var interests: Set<String> = []
    @State private var pickerItem: PhotosPickerItem?
    @State private var newImage: UIImage?
    @State private var removeImage = false
    @FocusState private var focus: Field?
    private enum Field { case name, bio }

    private let bioLimit = 100
    private var shownImage: UIImage? { removeImage ? nil : (newImage ?? store.profileImage) }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    private func close() { store.showEditProfile = false }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    photoSection
                    field("Name") {
                        TextField("Your name", text: $name).focused($focus, equals: .name).textContentType(.name).fieldStyle()
                    }
                    field("About me", note: "\(bio.count)/\(bioLimit)") {
                        TextField("One line your neighbors should know", text: $bio, axis: .vertical)
                            .lineLimit(2...4).focused($focus, equals: .bio).fieldStyle()
                            .onChange(of: bio) { if bio.count > bioLimit { bio = String(bio.prefix(bioLimit)) } }
                    }
                    field("I'm into") {
                        FlowLayout(spacing: 8) {
                            ForEach(Interest.allCases) { i in interestChip(i) }
                        }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.cream)
            .navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                CloseToolbarButton { close() }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.fontWeight(.semibold).disabled(!canSave) }
            }
        }
        .onAppear {
            name = store.me.name; bio = store.bio; interests = Set(store.interests)
        }
        .onChange(of: pickerItem) {
            guard let item = pickerItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    newImage = img.scaled(maxSide: 1200); removeImage = false
                }
            }
        }
    }

    private var photoSection: some View {
        VStack(spacing: 14) {
            ZStack {
                if let img = shownImage {
                    Color.clear.overlay(Image(uiImage: img).resizable().scaledToFill()).clipShape(Circle())
                } else {
                    Text(store.me.initials).font(.app(44, .heavy)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.primary.gradient, in: Circle())
                }
            }
            .frame(width: 128, height: 128)
            .overlay(Circle().stroke(Palette.surface, lineWidth: 4))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            HStack(spacing: 10) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(shownImage == nil ? "Add photo" : "Change photo", systemImage: "camera.fill")
                        .font(.app(14, .bold)).foregroundStyle(Palette.onPrimary)
                        .padding(.horizontal, 16).padding(.vertical, 10).background(Palette.primary, in: Capsule())
                }
                if shownImage != nil {
                    Button { newImage = nil; pickerItem = nil; removeImage = true } label: {
                        Text("Remove").font(.app(14, .semibold)).foregroundStyle(Palette.terracotta)
                            .padding(.horizontal, 16).padding(.vertical, 10).background(Palette.sand, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func interestChip(_ i: Interest) -> some View {
        let on = interests.contains(i.rawValue)
        return Button {
            withAnimation(.snappy(duration: 0.2)) { if on { interests.remove(i.rawValue) } else { interests.insert(i.rawValue) } }
        } label: {
            HStack(spacing: 6) {
                Text(i.rawValue).font(.app(14, .semibold))
            }
            .foregroundStyle(on ? Palette.onPrimary : Palette.ink)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(on ? Palette.primary : Palette.surface, in: Capsule())
            .overlay(Capsule().stroke(on ? Palette.primary : Palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func field<C: View>(_ title: String, note: String? = nil, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.fieldLabel).foregroundStyle(Palette.muted)
                Spacer()
                if let note { Text(note).font(.app(12)).foregroundStyle(Palette.muted) }
            }
            content()
        }
    }

    private func save() {
        let order = Interest.allCases.map(\.rawValue).filter { interests.contains($0) }
        store.updateProfile(name: name.trimmingCharacters(in: .whitespaces), bio: bio.trimmingCharacters(in: .whitespacesAndNewlines),
                            interests: order, image: newImage, removeImage: removeImage)
        close()
    }
}

private extension UIImage {
    /// Downscales big camera photos before they are stored.
    func scaled(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let f = maxSide / longest
        let target = CGSize(width: size.width * f, height: size.height * f)
        return UIGraphicsImageRenderer(size: target).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}


/// Steps a charity completes to earn the badge: confirm the email, then prove the website is theirs.
struct CharityVerifyView: View {
    let charity: APICharity
    @Environment(Store.self) private var store
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var message: String?
    @State private var busy = false
    @State private var failed = false

    private var current: APICharity { store.charityProfile ?? charity }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("To get the verified badge you need to do two things. We never check who you are, only that the email address and the website belong to the same organization.")
                        .font(.app(14)).foregroundStyle(Palette.muted)
                    step(1, "Confirm your email", done: current.emailConfirmed) {
                        Text("Your email must be on \(current.websiteHost) (Gmail and similar do not count). Paste the code from the email we sent.")
                            .font(.app(13)).foregroundStyle(Palette.muted)
                        TextField("Code from the email", text: $code).textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                        Button("Confirm email") { confirmEmail() }.disabled(code.count < 20 || busy)
                    }
                    step(2, "Prove your website is yours", done: current.websiteProven) {
                        Text("Create a text file at https://\(current.websiteHost)/.well-known/common-ground.txt that contains this code, then tap Check.")
                            .font(.app(13)).foregroundStyle(Palette.muted)
                        if let token = current.proofToken { Text(token).font(.system(.footnote, design: .monospaced)).textSelection(.enabled).padding(10).card() }
                        Button("Check my website") { checkWebsite() }.disabled(busy)
                    }
                    if let message {
                        if failed { ErrorBanner(text: message) }
                        else { Label(message, systemImage: "checkmark.circle.fill").font(.app(14, .semibold)).foregroundStyle(Palette.primary) }
                    }
                }
                .padding(20)
            }
            .background(Palette.cream).navigationTitle("Verify charity").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func step(_ n: Int, _ title: String, done: Bool, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(n). \(title)", systemImage: done ? "checkmark.circle.fill" : "circle").font(.app(16, .semibold))
                .foregroundStyle(done ? Palette.primary : Palette.ink)
            if !done { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func confirmEmail() {
        run { let r: APIActionResult = try await auth.api.request("/auth/email/verify", method: "POST", body: ["token": code.trimmingCharacters(in: .whitespacesAndNewlines)]); return r.message }
    }

    private func checkWebsite() {
        run { let _: APICharity = try await auth.api.request("/me/charity/check-website", method: "POST"); return "Website confirmed." }
    }

    private func run(_ work: @escaping () async throws -> String) {
        busy = true; message = nil; failed = false
        Task {
            do { message = try await work() } catch { message = friendlyMessage(error); failed = true }
            store.charityProfile = try? await auth.api.request("/me/charity")
            busy = false
        }
    }
}
