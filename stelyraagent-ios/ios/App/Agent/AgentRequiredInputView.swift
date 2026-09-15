import SwiftUI

@MainActor
struct AgentRequiredInputView: View {
    @ObservedObject var model: StelyraAgentLocalModel
    let interaction: AgentInteraction
    let context: AgentLocalContextSnapshot
    let onSubmit: ([String: AgentJSONValue], String, AgentLocalContextSnapshot) -> Void
    let onDecline: () -> Void

    @State private var selectedProfileIDs: [String: String]
    @State private var selectedLocations: [String: ChartLocationSelection]
    @State private var selectedDates: [String: Date]
    @State private var selectedEndDates: [String: Date]
    @State private var selectedResolutions: [String: String]
    @State private var locationIDs: [String: String]
    @State private var profilePickerRequirementID: String?
    @State private var showsProfiles = false
    @State private var showsPrimaryProfile = false
    @State private var locationPickerRequirementID: String?

    init(
        model: StelyraAgentLocalModel,
        interaction: AgentInteraction,
        context: AgentLocalContextSnapshot,
        onSubmit: @escaping ([String: AgentJSONValue], String, AgentLocalContextSnapshot) -> Void,
        onDecline: @escaping () -> Void
    ) {
        self.model = model
        self.interaction = interaction
        self.context = context
        self.onSubmit = onSubmit
        self.onDecline = onDecline

        let profiles = interaction.requirements
            .filter { $0.type == .profile && $0.role == "primary" && context.primaryIsConfigured && context.primary.isAstrologyComplete }
            .reduce(into: [String: String]()) { result, requirement in
                result[requirement.id] = "primary"
            }
        var locations: [String: ChartLocationSelection] = [:]
        var dates: [String: Date] = [:]
        var endDates: [String: Date] = [:]
        var resolutions: [String: String] = [:]
        var locationIDs: [String: String] = [:]
        let now = Date()
        let defaultEnd = Calendar.current.date(byAdding: .month, value: 3, to: now) ?? now
        for requirement in interaction.requirements {
            if requirement.type == .location, let location = context.locations[requirement.id], location.isValid {
                locations[requirement.id] = location
                locationIDs[requirement.id] = requirement.id
            }
            if requirement.type == .date { dates[requirement.id] = now }
            if requirement.type == .dateRange {
                dates[requirement.id] = now
                endDates[requirement.id] = defaultEnd
            }
            if requirement.type == .resolution,
               let option = requirement.options.first {
                resolutions[requirement.id] = option
            }
        }
        _selectedProfileIDs = State(initialValue: profiles)
        _selectedLocations = State(initialValue: locations)
        _selectedDates = State(initialValue: dates)
        _selectedEndDates = State(initialValue: endDates)
        _selectedResolutions = State(initialValue: resolutions)
        _locationIDs = State(initialValue: locationIDs)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "checklist")
                    .foregroundStyle(AppTheme.violet)
                Text(copy("Complete the missing information", "补充缺少的信息"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.violet)
            }
            Text(interaction.prompt)
                .font(.headline)
                .foregroundStyle(AppTheme.text)

            ForEach(interaction.requirements) { requirement in
                requirementView(requirement)
            }

            HStack {
                Button(copy("Cancel", "取消"), action: onDecline)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("agent.required-input.cancel")
                Spacer()
                Button(copy("Continue", "继续"), action: submit)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit)
                    .accessibilityIdentifier("agent.required-input.continue")
            }
        }
        .padding(16)
        .background(AppTheme.panel.opacity(0.88), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.line))
        .accessibilityIdentifier("agent.required-input")
        .sheet(isPresented: $showsProfiles) {
            StelyraAgentProfilesView(model: model) { person in
                guard let requirementID = profilePickerRequirementID, let person else { return }
                selectedProfileIDs[requirementID] = person.id.uuidString
            }
        }
        .sheet(isPresented: $showsPrimaryProfile) {
            StelyraAgentProfileView(model: model)
        }
        .sheet(item: Binding(
            get: { locationPickerRequirementID.map(RequiredLocationPickerID.init) },
            set: { locationPickerRequirementID = $0?.value }
        )) { item in
            AgentLocationPickerView(
                language: model.language,
                initialLocation: selectedLocations[item.value]
            ) { selection in
                selectedLocations[item.value] = selection
            }
        }
    }

    @ViewBuilder
    private func requirementView(_ requirement: AgentInteractionRequirement) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(requirement.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                if requirement.required {
                    Text(copy("Required", "必填"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.violet)
                }
            }

            switch requirement.type {
            case .profile:
                profileInput(requirement)
            case .location:
                locationInput(requirement)
            case .date:
                DatePicker(
                    requirement.label,
                    selection: Binding(
                        get: { selectedDates[requirement.id] ?? Date() },
                        set: { selectedDates[requirement.id] = $0 }
                    ),
                    displayedComponents: [.date]
                )
                .datePickerStyle(.compact)
                .foregroundStyle(AppTheme.text)
            case .dateRange:
                dateRangeInput(requirement)
            case .resolution:
                resolutionInput(requirement)
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private func profileInput(_ requirement: AgentInteractionRequirement) -> some View {
        if requirement.role == "primary" {
            if model.primaryProfileConfigured && model.profile.isAstrologyComplete {
                HStack {
                    Label("You · \(model.profile.name)", systemImage: "person.crop.circle.fill")
                        .foregroundStyle(AppTheme.text)
                    Spacer()
                    Button(copy("Edit", "编辑")) { showsPrimaryProfile = true }
                        .font(.caption.weight(.semibold))
                }
            } else {
                Button {
                    showsPrimaryProfile = true
                } label: {
                    Label(copy("Create your profile", "创建你的档案"), systemImage: "person.crop.circle.badge.plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("agent.required-input.create-primary-profile")
            }
        } else {
            let people = model.savedPeople.filter { $0.profile.isAstrologyComplete }
            if people.isEmpty {
                Text(copy("No complete saved profile is available yet.", "暂时没有可用的完整档案。"))
                    .font(.footnote)
                    .foregroundStyle(AppTheme.muted)
            }
            ForEach(people) { person in
                Button {
                    selectedProfileIDs[requirement.id] = person.id.uuidString
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: selectedProfileIDs[requirement.id] == person.id.uuidString ? "checkmark.circle.fill" : "circle")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.profile.name).foregroundStyle(AppTheme.text)
                            Text(person.relationship.title(language: model.language)).font(.caption).foregroundStyle(AppTheme.muted)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
            if requirement.allowCreate {
                Button {
                    profilePickerRequirementID = requirement.id
                    showsProfiles = true
                } label: {
                    Label(copy("Choose or add a profile", "选择或添加档案"), systemImage: "person.2.badge.plus")
                }
                .font(.caption.weight(.semibold))
                .accessibilityIdentifier("agent.required-input.add-profile")
            }
        }
    }

    @ViewBuilder
    private func locationInput(_ requirement: AgentInteractionRequirement) -> some View {
        if let location = selectedLocations[requirement.id] {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "mappin.circle.fill").foregroundStyle(AppTheme.violet)
                VStack(alignment: .leading, spacing: 2) {
                    Text(location.placeName).foregroundStyle(AppTheme.text)
                    Text(location.timezoneID).font(.caption).foregroundStyle(AppTheme.muted)
                }
                Spacer()
                Button(copy("Change", "更换")) { locationPickerRequirementID = requirement.id }
                    .font(.caption.weight(.semibold))
            }
        } else {
            Button {
                locationPickerRequirementID = requirement.id
            } label: {
                Label(copy("Choose location", "选择地点"), systemImage: "map")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("agent.required-input.choose-location")
        }
    }

    private func dateRangeInput(_ requirement: AgentInteractionRequirement) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            DatePicker(copy("Starts", "开始"), selection: Binding(
                get: { selectedDates[requirement.id] ?? Date() },
                set: { selectedDates[requirement.id] = $0 }
            ), displayedComponents: [.date])
            DatePicker(copy("Ends", "结束"), selection: Binding(
                get: { selectedEndDates[requirement.id] ?? Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date() },
                set: { selectedEndDates[requirement.id] = $0 }
            ), displayedComponents: [.date])
        }
    }

    private func resolutionInput(_ requirement: AgentInteractionRequirement) -> some View {
        let options = requirement.options.isEmpty ? interaction.options : requirement.options
        return Picker(requirement.label, selection: Binding(
            get: { selectedResolutions[requirement.id] ?? options.first ?? "" },
            set: { selectedResolutions[requirement.id] = $0 }
        )) {
            ForEach(options, id: \.self) { Text($0).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var canSubmit: Bool {
        interaction.requirements.allSatisfy { requirement in
            guard requirement.required else { return true }
            switch requirement.type {
            case .profile:
                if requirement.role == "primary" { return model.primaryProfileConfigured && model.profile.isAstrologyComplete }
                return selectedProfileIDs[requirement.id] != nil
            case .location:
                return selectedLocations[requirement.id] != nil
            case .date:
                return selectedDates[requirement.id] != nil
            case .dateRange:
                guard let start = selectedDates[requirement.id], let end = selectedEndDates[requirement.id] else { return false }
                return end >= start
            case .resolution:
                return !(selectedResolutions[requirement.id] ?? "").trimmed.isEmpty
            }
        }
    }

    private func submit() {
        guard canSubmit else { return }
        var result: [String: AgentJSONValue] = ["approved": .bool(true)]
        var fields: [String: AgentJSONValue] = [:]
        var subjects: [String: AgentJSONValue] = [:]
        var locations: [String: AgentJSONValue] = [:]
        var timeScope: [String: AgentJSONValue] = [:]
        var summary: [String] = []

        for requirement in interaction.requirements {
            switch requirement.type {
            case .profile:
                let value = requirement.role == "primary" ? "primary" : selectedProfileIDs[requirement.id]
                if let value {
                    let key = requirement.role == "primary" || requirement.role == "secondary"
                        ? (requirement.role ?? requirement.id)
                        : requirement.id
                    subjects[key] = .string(value)
                    if value == "primary" {
                        fields[requirement.id] = .string("You")
                        summary.append("You")
                    } else if let person = model.savedPeople.first(where: { $0.id.uuidString == value }) {
                        fields[requirement.id] = .string(person.profile.name)
                        summary.append(person.profile.name)
                    }
                }
            case .location:
                if let location = selectedLocations[requirement.id] {
                    let id = locationIDs[requirement.id] ?? "agent-location-\(requirement.id)"
                    locationIDs[requirement.id] = id
                    locations[requirement.id] = .string(id)
                    fields[requirement.id] = .string(location.placeName)
                    summary.append(location.placeName)
                }
            case .date:
                if let date = selectedDates[requirement.id] {
                    let value = Self.dateString(date)
                    fields[requirement.id] = .string(value)
                    timeScope["start"] = .string(value)
                    summary.append(value)
                }
            case .dateRange:
                if let start = selectedDates[requirement.id], let end = selectedEndDates[requirement.id] {
                    let startValue = Self.dateString(start)
                    let endValue = Self.dateString(end)
                    fields[requirement.id] = .string("\(startValue) – \(endValue)")
                    timeScope["start"] = .string(startValue)
                    timeScope["end"] = .string(endValue)
                    summary.append("\(startValue) – \(endValue)")
                }
            case .resolution:
                if let selection = selectedResolutions[requirement.id] ?? requirement.options.first ?? interaction.options.first {
                    result["selection"] = .string(selection)
                    fields[requirement.id] = .string(selection)
                    summary.append(selection)
                }
            }
        }

        if !fields.isEmpty { result["fields"] = .object(fields) }
        if !subjects.isEmpty { result["resolved_subjects"] = .object(subjects) }
        if !locations.isEmpty { result["resolved_locations"] = .object(locations) }
        if !timeScope.isEmpty { result["resolved_time_scope"] = .object(timeScope) }

        var updatedContext = AgentLocalContextSnapshot.from(model: model)
        for (id, location) in context.locations where updatedContext.locations[id] == nil {
            updatedContext.locations[id] = location
        }
        for requirement in interaction.requirements where requirement.type == .location {
            if let location = selectedLocations[requirement.id], let id = locationIDs[requirement.id] {
                updatedContext.add(location: location, id: id)
            }
        }
        onSubmit(result, summary.isEmpty ? "Provided required information" : summary.joined(separator: " · "), updatedContext)
    }

    private func copy(_ english: String, _ chinese: String) -> String {
        model.language == .simplifiedChinese ? chinese : english
    }

    private static func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

private struct RequiredLocationPickerID: Identifiable, Equatable {
    let value: String
    var id: String { value }
}
