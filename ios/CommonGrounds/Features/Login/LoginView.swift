import CoreLocation
import SwiftUI
import MapKit
import AuthenticationServices

struct LoginView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var loading = false
    @State private var showEmail = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Palette.cream.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image("LogoMark").resizable().scaledToFit().frame(width: 38, height: 38)
                    Text("common ground").font(.app(26, .bold)).tracking(-0.8).foregroundStyle(Palette.ink)
                }.padding(.top, 14)
                HStack(spacing: 10) {
                    VStack(spacing: 10) {
                        tile("ev-cleanup-2", height: 170); tile("comm-freimann", height: 120)
                    }
                    VStack(spacing: 10) {
                        tile("ev-sport-0", height: 118); tile("ev-garden-0", height: 172)
                    }
                }.frame(height: 300).padding(.horizontal, 20).padding(.top, 22)
                VStack(spacing: 8) {
                    Text("Find your people nearby.").font(.app(30, .bold)).tracking(-0.8)
                        .foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                    Text("Join events, share things and help out in your neighborhood.")
                        .font(.app(16)).foregroundStyle(Palette.muted).multilineTextAlignment(.center).padding(.horizontal, 36)
                }.padding(.top, 28)
                Spacer(minLength: 16)
                VStack(spacing: 12) {
                    SignInWithAppleButton(.continue) { request in
                        request.requestedScopes = [.fullName]
                    } onCompletion: { handle($0) }
                    .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                    .frame(height: 54).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button { showEmail = true } label: {
                        Label("Continue with email", systemImage: "envelope")
                            .font(.app(17, .semibold)).frame(maxWidth: .infinity).frame(height: 54)
                            .foregroundStyle(Palette.ink).background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.ink, lineWidth: 1.5))
                    }.buttonStyle(.plain)
                    if let errorMessage { ErrorBanner(text: errorMessage) }
                    Text("By continuing you agree to our Terms and Privacy Policy.")
                        .font(.app(12)).foregroundStyle(Palette.muted).multilineTextAlignment(.center).padding(.top, 4)
                }.padding(.horizontal, 20).padding(.bottom, 12)
            }
            if loading {
                Color.black.opacity(0.25).ignoresSafeArea()
                ProgressView().controlSize(.large).tint(Palette.primary)
                    .padding(28).background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card))
            }
        }
        .sheet(isPresented: $showEmail) {
            EmailAuthView(onSubmit: { try await submitEmail($0) })
        }
    }

    // MARK: Pieces

    private var brand: some View {
        HStack(spacing: 8) {
            Image("LogoMark").resizable().scaledToFit().frame(width: 38, height: 38)
            Text("common grounds").font(.app(26, .bold)).tracking(-0.8).foregroundStyle(Palette.ink)
                .baselineOffset(1.5)
        }
    }

    private var collage: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                tile("ev-cleanup-2", height: 170)
                tile("comm-freimann", height: 120)
            }
            VStack(spacing: 10) {
                tile("ev-sport-0", height: 118)
                tile("ev-garden-0", height: 172)
            }
        }
        .frame(height: 300)
    }

    private func tile(_ name: String, height: CGFloat) -> some View {
        Color.clear
            .frame(height: height)
            .overlay { Image(name).resizable().scaledToFill() }
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { errorMessage = friendlyMessage(error) }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                errorMessage = "Apple did not return an identity token."; return
            }
            let name = [credential.fullName?.givenName, credential.fullName?.familyName].compactMap { $0 }.joined(separator: " ")
            loading = true; errorMessage = nil
            Task {
                defer { loading = false }
                do { try await auth.signIn(identityToken: token, name: name.isEmpty ? nil : name) }
                catch { errorMessage = friendlyMessage(error) }
            }
        }
    }

    /// Returns true when the account must be confirmed by email first (the sheet then shows "check your inbox").
    private func submitEmail(_ form: EmailAuthForm) async throws -> Bool {
        loading = true; defer { loading = false }
        if form.signUp {
            let result: RegistrationResult
            if form.charity {
                result = try await auth.registerCharity(name: form.name, email: form.email, password: form.password,
                    legalName: form.legalName, websiteURL: form.websiteURL, donationURL: form.donationURL,
                    city: form.city, demoVerify: form.demoVerify)
            } else {
                result = try await auth.register(name: form.name, email: form.email, password: form.password)
            }
            if result == .needsEmailConfirmation { return true }
        } else { try await auth.signIn(email: form.email, password: form.password) }
        showEmail = false
        return false
    }
}

struct EmailAuthForm {
    var signUp: Bool; var charity: Bool; var name: String; var email: String; var password: String
    var legalName: String; var websiteURL: String; var donationURL: String; var city: String; var demoVerify: Bool
}

struct EmailAuthView: View {
    @Environment(\.dismiss) private var dismiss
    let onSubmit: (EmailAuthForm) async throws -> Bool
    @State private var sentTo: String?
    @State private var signUp = false; @State private var charity = false
    @State private var name = ""; @State private var email = ""; @State private var password = ""
    @State private var legalName = ""; @State private var websiteURL = "https://"; @State private var donationURL = "https://"
    @State private var city = "Munich"; @State private var demoVerify = false; @State private var busy = false; @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Mode", selection: $signUp) { Text("Log in").tag(false); Text("Sign up").tag(true) }.pickerStyle(.segmented)
                    Text(signUp ? "Create your account" : "Welcome back").font(.app(26, .bold)).tracking(-0.5)
                        .foregroundStyle(Palette.ink).padding(.top, 6)
                    if signUp {
                        Picker("Account type", selection: $charity) { Text("Neighbor").tag(false); Text("I’m a charity").tag(true) }.pickerStyle(.segmented)
                        TextField("Name", text: $name).textContentType(.name).fieldStyle()
                    }
                    TextField("Email", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                    SecureField("Password (8+ characters)", text: $password).textContentType(signUp ? .newPassword : .password).fieldStyle()
                    if signUp && charity {
                        Text("Official charity details").font(.app(17, .semibold)).foregroundStyle(Palette.ink).padding(.top, 4)
                        TextField("Legal organization name", text: $legalName).fieldStyle()
                        TextField("Official website", text: $websiteURL).keyboardType(.URL).textInputAutocapitalization(.never).fieldStyle()
                        TextField("Donation page", text: $donationURL).keyboardType(.URL).textInputAutocapitalization(.never).fieldStyle()
                        TextField("City", text: $city).fieldStyle()
                        #if DEBUG
                        Toggle("Skip verification (testing only)", isOn: $demoVerify).font(.app(15, .medium)).tint(Palette.primary)
                        #endif
                        Text("Real charity accounts are reviewed before receiving the verified badge.").font(.app(12)).foregroundStyle(Palette.muted)
                    }
                    if let error { ErrorBanner(text: error) }
                    PrimaryButton(title: signUp ? "Create account" : "Log in") { submit() }.padding(.top, 6).disabled(busy)
                }.padding(20)
            }.background(Palette.cream).navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .overlay { if let sentTo { checkInbox(sentTo) } }
            .toolbar { CloseToolbarButton { dismiss() } }
            .overlay { if busy { ProgressView().controlSize(.large).padding(24).background(Palette.surface, in: RoundedRectangle(cornerRadius: 16)) } }
        }.presentationDetents([.large])
    }

    /// Shown after sign-up when the account must be confirmed by email before the first login.
    private func checkInbox(_ address: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "envelope.badge").font(.system(size: 44)).foregroundStyle(Palette.primary)
            Text("Check your inbox").font(.app(26, .bold)).tracking(-0.5).foregroundStyle(Palette.ink)
            Text("We sent a confirmation link to \(address). Open it, tap Confirm, then log in here.")
                .font(.app(15)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            Text("Nothing there? Look in your spam folder.").font(.app(13)).foregroundStyle(Palette.muted)
            PrimaryButton(title: "Back to log in") { sentTo = nil; signUp = false; password = "" }.padding(.top, 8)
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.cream)
    }

    private func submit() {
        error = nil; busy = true
        let form = EmailAuthForm(signUp: signUp, charity: charity, name: name, email: email, password: password,
            legalName: legalName, websiteURL: websiteURL, donationURL: donationURL, city: city, demoVerify: demoVerify)
        Task {
            do { if try await onSubmit(form) { sentTo = email.trimmingCharacters(in: .whitespaces); busy = false } }
            catch let e { self.error = friendlyMessage(e); busy = false }
        }
    }
}

// MARK: - First-run onboarding (interests, location, communities)

struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var step = 0
    @State private var interests: Set<Interest> = []
    @State private var location = LocationProvider()
    @State private var asked = false
    @State private var cityID: String?
    @State private var userCoord: CLLocationCoordinate2D?
    @State private var picked: Set<String> = []
    @State private var camera: MapCameraPosition = .region(OnboardingView.overview)

    private let steps = 3
    /// All the cities around Munich, shown until a city is chosen.
    private static let overview = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 48.20, longitude: 11.58),
                                                     span: MKCoordinateSpan(latitudeDelta: 0.55, longitudeDelta: 0.75))

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                switch step {
                case 0: interestsStep
                case 1: locationStep
                default: communitiesStep
                }
            }
            .id(step)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.cream.ignoresSafeArea())
        #if DEBUG
        .task {
            // `-onboardingStep 1 -onboardingCity munich` jumps to a screen (simulator checks)
            let d = UserDefaults.standard
            if let c = d.string(forKey: "onboardingCity"), !c.isEmpty { cityID = c; zoom(to: c) }
            // `-onboardingInterests "Cycling,Gardening"` preselects interests
            if let list = d.string(forKey: "onboardingInterests") { interests = Set(list.split(separator: ",").compactMap { Interest(rawValue: String($0)) }) }
            if d.object(forKey: "onboardingStep") != nil { step = d.integer(forKey: "onboardingStep"); if step == 2 { prepareSuggestions() } }
            // `-onboardingFinish YES` joins the suggested communities and starts the app (after the communities are loaded)
            if d.bool(forKey: "onboardingFinish") {
                try? await Task.sleep(for: .seconds(3))
                prepareSuggestions(); finish()
            }
        }
        #endif
        .onChange(of: cityID) { zoom(to: cityID) }
        // the location can arrive before the communities are loaded: choose the city once they are there
        .onChange(of: cities.count) {
            if cityID == nil, let c = userCoord { cityID = nearestCity(to: c)?.id }
        }
        .onChange(of: location.coordinate?.latitude) {
            guard let c = location.coordinate else { return }
            userCoord = c
            cityID = nearestCity(to: c)?.id
        }
    }

    // MARK: Chrome

    private var header: some View {
        HStack(spacing: 14) {
            Button { go(step - 1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.ink)
                    .frame(width: 36, height: 36)
            }
            .opacity(step == 0 ? 0 : 1).disabled(step == 0)
            HStack(spacing: 6) {
                ForEach(0..<steps, id: \.self) { i in
                    Capsule().fill(i <= step ? Palette.primary : Palette.sand).frame(height: 5)
                }
            }
            Group {
                if step == 0 {
                    Button("Skip") { prepareSuggestions(); go(1) }
                        .font(.app(14, .semibold)).foregroundStyle(Palette.muted)
                } else { Color.clear }
            }
            .frame(width: 44, height: 36)
        }
        .padding(.horizontal, 16).padding(.top, 8)
        .animation(.snappy, value: step)
    }

    private func page<C: View>(title: String, subtitle: String, button: String, enabled: Bool = true,
                               action: @escaping () -> Void, @ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(.app(30, .heavy)).tracking(-0.6).foregroundStyle(Palette.ink)
                        Text(subtitle).font(.app(16)).foregroundStyle(Palette.muted)
                    }
                    content()
                }
                .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 20)
            }
            PrimaryButton(title: button, tint: enabled ? Palette.primary : Palette.muted.opacity(0.5), action: action)
                .disabled(!enabled)
                .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    private func go(_ to: Int) {
        withAnimation(.snappy(duration: 0.3)) { step = max(0, min(steps - 1, to)) }
    }

    // MARK: 1 · Interests

    private static let minInterests = 3

    private var interestsStep: some View {
        let need = max(0, Self.minInterests - interests.count)
        return page(title: "What are you into?",
                    subtitle: "Pick at least \(Self.minInterests). We'll tailor events, requests and communities to you.",
                    button: need == 0 ? "Continue" : "Pick \(need) more", enabled: need == 0, action: { go(1) }) {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(Interest.groups, id: \.title) { group in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(group.title).font(.sectionTitle).foregroundStyle(Palette.ink)
                        FlowLayout(spacing: 8) {
                            ForEach(group.items) { i in
                                FilterChip(title: i.rawValue, selected: interests.contains(i)) {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        if interests.contains(i) { interests.remove(i) } else { interests.insert(i) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 2 · Location

    private var cities: [Community] { store.communities.filter { $0.kind == .city } }

    private var locationStep: some View {
        page(title: "Where are you based?", subtitle: "We use your location only to show communities and events nearby.",
             button: "Continue", enabled: cityID != nil, action: { prepareSuggestions(); go(2) }) {
            VStack(alignment: .leading, spacing: 18) {
                Button { asked = true; location.start() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "location.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.primary)
                            .frame(width: 44, height: 44).background(Palette.primary.opacity(0.12), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(userCoord == nil ? "Use my current location" : "Location found").font(.app(16, .bold)).foregroundStyle(Palette.ink)
                            Text(locationHint).font(.app(13)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        if userCoord != nil { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.primary) }
                    }
                    .padding(14).card()
                }
                .buttonStyle(.plain)

                cityMap

                VStack(alignment: .leading, spacing: 10) {
                    Text("Or pick your city").font(.fieldLabel).foregroundStyle(Palette.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(cities) { c in
                                CategoryChip(title: c.name, symbol: "person.3.fill", tint: Palette.primary, selected: cityID == c.id) {
                                    cityID = c.id; userCoord = nil
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.horizontal, -20)
                }
            }
        }
    }

    /// Same look as the map in "Find communities": city outlines, the chosen one highlighted and labelled.
    private var cityMap: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            UserAnnotation()
            ForEach(cities) { c in
                if let pts = CityBoundaries.all[c.id] {
                    let on = c.id == cityID
                    MapPolygon(coordinates: pts)
                        .foregroundStyle(Palette.primary.opacity(on ? 0.25 : 0.07))
                        .stroke(Palette.primary.opacity(on ? 1 : 0.5), lineWidth: on ? 3.5 : 1.5)
                }
            }
            ForEach(cities.filter { $0.id == cityID }) { c in
                Annotation("", coordinate: labelPosition(c), anchor: .center) {
                    Text(c.name).font(.app(12, .bold)).foregroundStyle(Palette.primary)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Palette.surface.opacity(0.94), in: Capsule())
                        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                }
            }
        }
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }

    private func labelPosition(_ c: Community) -> CLLocationCoordinate2D {
        guard let pts = CityBoundaries.all[c.id], !pts.isEmpty else { return CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude) }
        return CLLocationCoordinate2D(latitude: pts.map(\.latitude).reduce(0, +) / Double(pts.count),
                                      longitude: pts.map(\.longitude).reduce(0, +) / Double(pts.count))
    }

    private func zoom(to id: String?) {
        guard let id, let c = cities.first(where: { $0.id == id }) else { return }
        let region: MKCoordinateRegion
        if let pts = CityBoundaries.all[id], !pts.isEmpty {
            let lats = pts.map(\.latitude), lons = pts.map(\.longitude)
            region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2, longitude: (lons.min()! + lons.max()!) / 2),
                span: MKCoordinateSpan(latitudeDelta: (lats.max()! - lats.min()!) * 1.08, longitudeDelta: (lons.max()! - lons.min()!) * 1.08))
        } else {
            region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude),
                                        span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))
        }
        withAnimation(.easeInOut(duration: 0.6)) { camera = .region(region) }
    }

    private var locationHint: String {
        if let city = cityID.flatMap({ id in cities.first { $0.id == id } }), userCoord != nil { return "Closest city: \(city.name)" }
        return asked ? "Waiting for your location …" : "Nothing is shared with other people."
    }

    // MARK: 3 · Communities

    private var communitiesStep: some View {
        let list = suggestions
        return page(title: "Your communities", subtitle: "A good start, picked for you. Change anything you like.",
                    button: picked.isEmpty ? "Pick at least one" : "Join \(picked.count) and start",
                    enabled: !picked.isEmpty, action: finish) {
            VStack(spacing: 10) {
                ForEach(list) { c in
                    let on = picked.contains(c.id)
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { if on { picked.remove(c.id) } else { picked.insert(c.id) } }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: c.symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 44, height: 44).background(c.tint.gradient, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.app(16, .bold)).foregroundStyle(Palette.ink).lineLimit(1)
                                Text("\(c.kind.rawValue) · \(c.members) members").font(.app(13)).foregroundStyle(Palette.muted)
                                if let why = store.matches(community: c, interests: chosen).first { ForYouPill(interest: why).padding(.top, 2) }
                            }
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                                .foregroundStyle(on ? Palette.primary : Palette.line)
                        }
                        .padding(12).card()
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(on ? Palette.primary : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Suggestions

    private var center: CLLocationCoordinate2D {
        if let userCoord { return userCoord }
        if let c = cityID.flatMap({ id in cities.first { $0.id == id } }) { return CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude) }
        return LocationProvider.fallback
    }

    private func km(_ c: Community, from o: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: c.latitude, longitude: c.longitude).distance(from: CLLocation(latitude: o.latitude, longitude: o.longitude)) / 1000
    }

    private func nearestCity(to o: CLLocationCoordinate2D) -> Community? {
        // far from every city (e.g. the simulator's default location): fall back to Munich so the app is never empty
        if let within = cities.first(where: { c in CityBoundaries.all[c.id].map { Self.contains($0, o) } ?? false }) { return within }
        let best = cities.min { km($0, from: o) < km($1, from: o) }
        if let best, km(best, from: o) < 80 { return best }
        return cities.first { $0.id == "munich" } ?? cities.first
    }

    /// The city, the closest neighborhoods and interest communities that match what the user picked.
    private var suggestions: [Community] {
        let o = center
        var out: [Community] = []
        if let id = cityID, let city = cities.first(where: { $0.id == id }) { out.append(city) }
        out += neighborhoods(around: o)
        // interest communities: the ones that match what was picked come first (most matches, then nearest)
        let clubs = store.communities.filter { $0.kind == .interest }
            .map { (c: $0, hits: store.matches(community: $0, interests: chosen).count) }
            .sorted { $0.hits != $1.hits ? $0.hits > $1.hits : km($0.c, from: o) < km($1.c, from: o) }
        let relevant = clubs.filter { $0.hits > 0 }
        out += (relevant.isEmpty ? clubs : relevant).prefix(5).map(\.c)
        var seen = Set<String>()
        return out.filter { seen.insert($0.id).inserted }
    }

    /// The neighborhood the location lies in first (by its outline, or its radius), then the closest other one.
    private func neighborhoods(around o: CLLocationCoordinate2D) -> [Community] {
        // only neighborhoods of the chosen city (Garching has none: its neighbor Freimann belongs to Munich)
        let outline = cityID.flatMap { CityBoundaries.all[$0] }
        let all = store.communities.filter { c in
            guard c.kind == .neighborhood else { return false }
            guard let outline else { return true }
            return Self.contains(outline, CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude))
        }
        let here = all.filter { c in
            if let pts = DistrictBoundaries.all[c.id], pts.count > 2 { return Self.contains(pts, o) }
            return km(c, from: o) * 1000 <= c.radiusMeters
        }
        let near = all.filter { c in !here.contains { $0.id == c.id } }.sorted { km($0, from: o) < km($1, from: o) }
        // the smallest area that contains the location is the most specific one
        let inside = here.sorted { $0.radiusMeters < $1.radiusMeters }
        let ids = Set(inside.map(\.id))
        return Array((inside + near).prefix(2)).filter { c in km(c, from: o) < 15 || ids.contains(c.id) }
    }

    private static func contains(_ pts: [CLLocationCoordinate2D], _ p: CLLocationCoordinate2D) -> Bool {
        var inside = false
        var j = pts.count - 1
        for i in pts.indices {
            let a = pts[i], b = pts[j]
            if (a.latitude > p.latitude) != (b.latitude > p.latitude),
               p.longitude < (b.longitude - a.longitude) * (p.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude { inside.toggle() }
            j = i
        }
        return inside
    }

    /// What was picked, in the order of the catalog.
    private var chosen: [Interest] { Interest.allCases.filter { interests.contains($0) } }

    private func prepareSuggestions() { picked = Set(suggestions.map(\.id)) }

    private func finish() {
        let o = center
        store.finishOnboarding(joining: suggestions.map(\.id).filter { picked.contains($0) }, origin: (lat: o.latitude, lon: o.longitude),
                               interests: chosen.map(\.rawValue))
    }
}
