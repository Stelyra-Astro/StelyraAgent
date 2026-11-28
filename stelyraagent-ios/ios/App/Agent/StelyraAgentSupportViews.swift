import SwiftUI

struct StelyraAgentProfileView: View {
    @ObservedObject var model: StelyraAgentLocalModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var birthDate = Date()
    @State private var placeName: String = ""
    @State private var timezoneID: String = TimeZone.current.identifier
    @State private var latitude: String = ""
    @State private var longitude: String = ""
    @State private var showsLocationPicker = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Your profile") {
                    TextField("Name", text: $name)
                    DatePicker("Birth date & time", selection: $birthDate)
                    Button {
                        showsLocationPicker = true
                    } label: {
                        Label(
                            placeName.trimmed.isEmpty ? "Choose on map" : "Change location",
                            systemImage: "map"
                        )
                    }
                    .accessibilityIdentifier("agent.profile.choose-location")
                    TextField("Birth city", text: $placeName)
                    TextField("Timezone", text: $timezoneID)
                    TextField("Latitude", text: $latitude).keyboardType(.numbersAndPunctuation)
                    TextField("Longitude", text: $longitude).keyboardType(.numbersAndPunctuation)
                }
                Section {
                    Text("Birth date and time and birth city stay on this iPhone for local chart calculation. With your consent, the AI receives the active question, selected people context, and the choices or answers needed for the active analysis, together with calculated astrology evidence—not raw birth fields or precise coordinates.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Me")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!draftProfile.isAstrologyComplete)
                }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $showsLocationPicker) {
                AgentLocationPickerView(
                    language: model.language,
                    initialLocation: currentLocationSelection
                ) { selected in
                    apply(selected)
                }
            }
        }
    }

    private var currentLocationSelection: ChartLocationSelection? {
        guard let lat = Double(latitude), let lon = Double(longitude),
              !placeName.trimmed.isEmpty, !timezoneID.trimmed.isEmpty
        else { return nil }
        return ChartLocationSelection(
            placeName: placeName.trimmed,
            timezoneID: timezoneID.trimmed,
            latitude: lat,
            longitude: lon
        )
    }

    private func load() {
        guard model.primaryProfileConfigured else { return }
        let p = model.profile
        name = p.name
        birthDate = p.birthDateUTC
        placeName = p.placeName
        timezoneID = p.timezoneID
        latitude = String(p.latitude)
        longitude = String(p.longitude)
    }

    private func save() {
        guard let lat = Double(latitude), let lon = Double(longitude) else { return }
        let profile = UserProfile(
            name: name.trimmed,
            birthDateUTC: birthDate,
            placeName: placeName.trimmed,
            timezoneID: timezoneID.trimmed.isEmpty ? TimeZone.current.identifier : timezoneID.trimmed,
            latitude: lat,
            longitude: lon,
            avatarData: model.primaryProfileConfigured ? model.profile.avatarData : nil
        )
        guard profile.isAstrologyComplete else { return }
        model.savePrimaryProfile(profile)
        dismiss()
    }

    private var draftProfile: UserProfile {
        UserProfile(
            name: name,
            birthDateUTC: birthDate,
            placeName: placeName,
            timezoneID: timezoneID,
            latitude: Double(latitude) ?? .nan,
            longitude: Double(longitude) ?? .nan,
            avatarData: model.primaryProfileConfigured ? model.profile.avatarData : nil
        )
    }

    private func apply(_ selection: ChartLocationSelection) {
        placeName = selection.placeName
        timezoneID = selection.timezoneID
        latitude = String(selection.latitude)
        longitude = String(selection.longitude)
    }
}

struct StelyraAgentProfilesView: View {
    @ObservedObject var model: StelyraAgentLocalModel
    let onSelect: ((SavedPerson?) -> Void)?
    @Environment(\.dismiss) private var dismiss

    @State private var editingPerson: SavedPerson?
    @State private var addsPerson = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        onSelect?(nil)
                        if onSelect != nil { dismiss() }
                    } label: {
                        profileRow(initials: model.primaryProfileConfigured ? model.profile.initials : "Y", title: "You", subtitle: model.primaryProfileConfigured ? "Primary profile · birth data complete" : "Primary profile · birth data needed")
                    }
                    .buttonStyle(.plain)
                }
                Section("Saved people") {
                    if model.savedPeople.isEmpty {
                        Text("No saved people yet.").foregroundStyle(.secondary)
                    }
                    ForEach(model.savedPeople) { person in
                        Button {
                            if onSelect != nil {
                                if person.profile.isAstrologyComplete {
                                    onSelect?(person)
                                    dismiss()
                                } else {
                                    editingPerson = person
                                }
                            } else {
                                editingPerson = person
                            }
                        } label: {
                            profileRow(
                                initials: person.profile.initials,
                                title: person.profile.name.isEmpty ? "Unnamed profile" : person.profile.name,
                                subtitle: person.profile.isAstrologyComplete
                                    ? person.relationship.title(language: model.language)
                                    : "Incomplete · tap to finish birth data"
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("agent.person.\(person.id.uuidString)")
                    }
                    .onDelete { offsets in
                        for index in offsets { model.deletePerson(id: model.savedPeople[index].id) }
                    }
                }
            }
            .navigationTitle("Profiles")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add", systemImage: "plus") { addsPerson = true }
                        .accessibilityIdentifier("agent.profiles.add")
                }
            }
            .sheet(item: $editingPerson) { person in StelyraAgentPersonEditorView(model: model, person: person) }
            .sheet(isPresented: $addsPerson) {
                StelyraAgentPersonEditorView(
                    model: model,
                    person: SavedPerson.new(using: model.primaryProfileConfigured ? model.profile : UserProfile.emptyDraft())
                )
            }
        }
    }

    private func profileRow(initials: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Text(initials.isEmpty ? "?" : initials)
                .font(.caption.bold())
                .frame(width: 36, height: 36)
                .background(AppTheme.panelRaised, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(AppTheme.text)
                Text(subtitle).font(.caption).foregroundStyle(AppTheme.muted)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

private struct StelyraAgentPersonEditorView: View {
    @ObservedObject var model: StelyraAgentLocalModel
    let person: SavedPerson
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var birthDate: Date
    @State private var placeName: String
    @State private var timezoneID: String
    @State private var latitude: String
    @State private var longitude: String
    @State private var relationship: PersonRelationship
    @State private var showsLocationPicker = false

    init(model: StelyraAgentLocalModel, person: SavedPerson) {
        self.model = model
        self.person = person
        _name = State(initialValue: person.profile.name)
        _birthDate = State(initialValue: person.profile.birthDateUTC)
        _placeName = State(initialValue: person.profile.placeName)
        _timezoneID = State(initialValue: person.profile.timezoneID)
        _latitude = State(initialValue: String(person.profile.latitude))
        _longitude = State(initialValue: String(person.profile.longitude))
        _relationship = State(initialValue: person.relationship)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Relationship", selection: $relationship) {
                    ForEach(PersonRelationship.allCases) { relation in Text(relation.title(language: model.language)).tag(relation) }
                }
                DatePicker("Birth date & time", selection: $birthDate)
                Button {
                    showsLocationPicker = true
                } label: {
                    Label(
                        placeName.trimmed.isEmpty ? "Choose on map" : "Change location",
                        systemImage: "map"
                    )
                }
                .accessibilityIdentifier("agent.saved-person.choose-location")
                TextField("Birth city", text: $placeName)
                TextField("Timezone", text: $timezoneID)
                TextField("Latitude", text: $latitude).keyboardType(.numbersAndPunctuation)
                TextField("Longitude", text: $longitude).keyboardType(.numbersAndPunctuation)
            }
            .navigationTitle(person.profile.name.trimmed.isEmpty ? "Add Person" : "Edit Person")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!draftProfile.isAstrologyComplete)
                }
            }
            .sheet(isPresented: $showsLocationPicker) {
                AgentLocationPickerView(
                    language: model.language,
                    initialLocation: currentLocationSelection
                ) { selected in
                    apply(selected)
                }
            }
        }
    }

    private var currentLocationSelection: ChartLocationSelection? {
        guard let lat = Double(latitude), let lon = Double(longitude),
              !placeName.trimmed.isEmpty, !timezoneID.trimmed.isEmpty
        else { return nil }
        return ChartLocationSelection(
            placeName: placeName.trimmed,
            timezoneID: timezoneID.trimmed,
            latitude: lat,
            longitude: lon
        )
    }

    private func save() {
        guard let lat = Double(latitude), let lon = Double(longitude) else { return }
        let profile = UserProfile(
            name: name.trimmed,
            birthDateUTC: birthDate,
            placeName: placeName.trimmed,
            timezoneID: timezoneID.trimmed.isEmpty ? TimeZone.current.identifier : timezoneID.trimmed,
            latitude: lat,
            longitude: lon,
            avatarData: person.profile.avatarData
        )
        guard profile.isAstrologyComplete else { return }
        model.savePerson(SavedPerson(
            id: person.id,
            profile: profile,
            relationship: relationship
        ))
        dismiss()
    }

    private var draftProfile: UserProfile {
        UserProfile(
            name: name,
            birthDateUTC: birthDate,
            placeName: placeName,
            timezoneID: timezoneID,
            latitude: Double(latitude) ?? .nan,
            longitude: Double(longitude) ?? .nan,
            avatarData: person.profile.avatarData
        )
    }

    private func apply(_ selection: ChartLocationSelection) {
        placeName = selection.placeName
        timezoneID = selection.timezoneID
        latitude = String(selection.latitude)
        longitude = String(selection.longitude)
    }
}

struct StelyraAgentSettingsView: View {
    @ObservedObject var model: StelyraAgentLocalModel
    let availableModels: [AgentModelOption]
    @Binding var selectedModelID: String?
    @State private var showsAIConsent = false

    var body: some View {
        NavigationStack {
            Form {
                Section("AI") {
                    if !availableModels.isEmpty {
                        Picker("Model", selection: Binding(
                            get: { selectedModelID ?? availableModels.first?.id ?? "" },
                            set: { selectedModelID = $0 }
                        )) {
                            ForEach(availableModels) { option in
                                Text("\(option.label) · \(option.creditsRequired) Credit\(option.creditsRequired == 1 ? "" : "s")").tag(option.id)
                            }
                        }
                    }
                    Toggle("Allow AI analysis", isOn: Binding(
                        get: { model.aiConsentGranted },
                        set: { enabled in
                            if enabled { showsAIConsent = true }
                            else { model.revokeAIConsent() }
                        }
                    ))
                    .accessibilityIdentifier("agent.settings.ai-consent")
                    Text("AI analysis uses DeepSeek to interpret selected chart evidence. You can withdraw permission here at any time.")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.muted)
                }
                Section("Display") {
                    Picker("Appearance", selection: $model.appearance) {
                        ForEach(AppAppearance.allCases) { Text($0.title(language: model.language)).tag($0) }
                    }
                    Picker("Text size", selection: $model.fontSize) {
                        ForEach(AppFontSize.allCases) { Text($0.title(language: model.language)).tag($0) }
                    }
                }
                Section("Privacy & terms") {
                    Text("Conversations, profiles, charts, and saved analyses stay on this iPhone. Sign in with Apple manages your account and Credits, not chat sync. Deleting the app deletes this local history.")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.muted)
                    Link("Privacy Policy", destination: StelyraAgentLegalLinks.privacy)
                        .accessibilityIdentifier("agent.settings.privacy-policy")
                    Link("Terms of Use", destination: StelyraAgentLegalLinks.eula)
                        .accessibilityIdentifier("agent.settings.terms-of-use")
                }
                Section("Open source") {
                    Link("Source code and licenses", destination: URL(string: "https://github.com/Stelyra-Astro/StelyraAgent")!)
                    Text("Stelyra Agent source is available on GitHub. Third-party components keep their own licenses.")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.muted)
                }
                Section("About") {
                    LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"))")
                }
            }
            .navigationTitle("Settings")
            .alert("Allow AI Analysis", isPresented: $showsAIConsent) {
                Button("Not Now", role: .cancel) { }
                Button("Allow") { model.grantAIConsent() }
            } message: {
                Text("Your question, selected context, bounded relevant conversation memory, and calculated chart evidence will be sent to the Stelyra Runtime and DeepSeek for AI analysis. Raw birth fields and precise coordinates are not sent as chart data unless you type them into your question.")
            }
        }
    }
}

struct StelyraAgentInfoView: View {
    let title: String
    let symbol: String
    let paragraphs: [String]
    var supportEmail: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: symbol).font(.largeTitle).foregroundStyle(AppTheme.violet)
                    ForEach(paragraphs, id: \.self) { Text($0).foregroundStyle(AppTheme.text) }
                    if let supportEmail,
                       let destination = URL(string: "mailto:\(supportEmail)") {
                        Link(supportEmail, destination: destination)
                            .font(.body.weight(.semibold))
                            .accessibilityIdentifier("agent.support.email")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(ScreenBackground())
            .navigationTitle(title)
        }
    }
}

enum StelyraAgentLegalLinks {
    static let privacy = URL(string: "https://stelyra-astro.github.io/StelyraAgent/privacy/")!
    static let eula = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

struct StelyraAgentLegalLinksView: View {
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !compact {
                Text("Policies")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.text)
            }
            HStack(spacing: 16) {
                Link("Privacy Policy", destination: StelyraAgentLegalLinks.privacy)
                    .accessibilityIdentifier("agent.legal.privacy")
                Link("Terms of Use", destination: StelyraAgentLegalLinks.eula)
                    .accessibilityIdentifier("agent.legal.terms")
            }
            .font(.footnote.weight(.semibold))
        }
        .padding(compact ? 0 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(compact ? .clear : AppTheme.panel.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            if !compact {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(AppTheme.line)
            }
        }
    }
}

struct AgentCreditsSummaryView: View {
    @ObservedObject var account: AgentAccountCoordinator
    @ObservedObject var revenueCat: AgentRevenueCatCoordinator
    let openAccount: () -> Void
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Text("Available").font(.caption).foregroundStyle(AppTheme.muted)
                    Text(account.credits.map(String.init) ?? "—").font(.system(size: 44, weight: .bold))
                    Text("Credits are reserved when analysis begins and committed only after the result is safely stored on this iPhone.")
                        .font(.footnote).foregroundStyle(AppTheme.muted).multilineTextAlignment(.center)
                    if account.isSignedIn {
                        AgentRevenueCatPaywallView(revenueCat: revenueCat)
                            .frame(maxWidth: .infinity, minHeight: 360)
                    } else {
                        Button("Sign in to buy Credits", action: openAccount).buttonStyle(.borderedProminent)
                    }
                    Spacer(minLength: 12)
                }
                .padding(24)
            }
            .background(ScreenBackground())
            .navigationTitle("Credits")
        }
    }
}
