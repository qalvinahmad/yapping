import SwiftUI
import YappingCore

private let accent = Color(red: 0.353, green: 0.373, blue: 0.812)

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                recordButton
                statusText
                if let error = model.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
                if model.permissionBlocked {
                    Button("Open Settings", action: model.openSystemSettings)
                        .buttonStyle(.bordered)
                }
                if !model.result.isEmpty {
                    resultCard
                }
                if let summary = model.summaryText {
                    summaryCard(summary)
                }
                if !model.inbox.isEmpty {
                    inboxSection
                }
                if !model.history.isEmpty {
                    historySection
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: model.settings) { updated in
                model.saveSettings(updated)
            }
        }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 10) {
                Circle().fill(accent).frame(width: 12, height: 12)
                Text("Yapping").font(.title3.weight(.semibold))
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Settings")
        }
    }

    private var recordButton: some View {
        Button(action: model.toggleRecording) {
            Image(systemName: model.phase == .recording ? "stop.fill" : "mic")
                .font(.system(size: 30))
                .foregroundStyle(.white)
                .frame(width: 96, height: 96)
                .background(
                    Circle().fill(
                        model.phase == .recording
                            ? Color.red.opacity(0.85)
                            : model.phase == .processing ? Color.gray : accent))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.phase == .recording ? "Finish dictation" : "Start dictation")
        .disabled(model.phase == .processing || model.missingKey)
        .opacity(model.missingKey ? 0.45 : 1)
        .padding(.top, 20)
    }

    private var statusText: some View {
        VStack(spacing: 6) {
            Text(
                model.missingKey
                    ? "Add an API key in Settings (\(model.settings.provider.label))"
                    : model.phase == .idle
                        ? (model.status.isEmpty ? "Click to dictate" : model.status)
                        : model.phase == .recording
                            ? "Recording — click to finish" : model.status
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

            if model.phase == .recording {
                Button("Cancel", action: model.cancelRecording)
                    .buttonStyle(.borderless)
            }
        }
    }

    private var resultCard: some View {
        let displayText = model.translatedResult ?? model.result
        return VStack(alignment: .leading, spacing: 10) {
            Text(displayText).textSelection(.enabled)
            if let translated = model.translatedResult, !translated.isEmpty {
                Text("Original: \(model.result)")
                    .font(.footnote)
                    .italic()
                    .foregroundStyle(.secondary)
            }
            Button {
                model.copyToClipboard(displayText)
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardBackground)
    }

    /// Voice Command "summarize" result — dismissible summary of recent dictations.
    private func summaryCard(_ summary: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SUMMARY")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .kerning(1.2)
            Text(summary).textSelection(.enabled)
            Button("Dismiss") {
                model.summaryText = nil
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardBackground)
    }

    private func kindColor(_ kind: CapturedKind) -> Color {
        switch kind {
        case .task: return Color(red: 0.18, green: 0.49, blue: 0.26)
        case .idea: return Color(red: 0.63, green: 0.42, blue: 0.12)
        case .reminder: return Color(red: 0.69, green: 0.29, blue: 0.29)
        case .journal: return Color(red: 0.42, green: 0.31, blue: 0.70)
        case .note: return accent
        case .question: return Color(red: 0.18, green: 0.45, blue: 0.57)
        case .shopping: return Color(red: 0.66, green: 0.24, blue: 0.47)
        case .event: return Color(red: 0.21, green: 0.40, blue: 0.66)
        }
    }

    private var inboxSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let query = model.searchQuery {
                    Text("SEARCH: \"\(query)\"")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .kerning(1.2)
                    Spacer()
                    Button("Clear search") {
                        model.searchQuery = nil
                    }
                    .buttonStyle(.borderless)
                } else {
                    Text("AI INBOX")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .kerning(1.2)
                    Spacer()
                    Button(role: .destructive, action: model.clearInbox) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                }
            }
            ForEach(model.visibleInbox) { entry in
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        model.toggleInboxDone(entry.id)
                    } label: {
                        Image(systemName: entry.done ? "checkmark.square.fill" : "square")
                            .foregroundStyle(entry.done ? accent : .secondary)
                    }
                    .buttonStyle(.borderless)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.item.title)
                            .fontWeight(.medium)
                            .strikethrough(entry.done)
                            .foregroundStyle(entry.done ? .secondary : .primary)
                        if let details = entry.item.details {
                            Text(details).font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            Text(entry.item.kind.rawValue)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(kindColor(entry.item.kind).opacity(0.14))
                                .foregroundStyle(kindColor(entry.item.kind))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            Group {
                                if let due = entry.item.due { Text("due: \(due)") }
                                if let person = entry.item.person { Text(person) }
                                if let project = entry.item.project { Text(project) }
                                if let priority = entry.item.priority {
                                    Text(priority.rawValue)
                                }
                                if let mood = entry.item.mood { Text("mood: \(mood)") }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        actionRow(for: entry)
                        if let related = model.related[entry.id], !related.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "link")
                                Text("Related: " + related.map(\.title).joined(separator: ", "))
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button {
                        model.deleteInboxEntry(entry.id)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(cardBackground)
            }
        }
        .padding(.top, 20)
    }

    /// Native Action Engine buttons: EventKit reminder/calendar, mailto email.
    @ViewBuilder
    private func actionRow(for entry: InboxEntry) -> some View {
        let planned = planAction(entry.item, Date())
        if planned != nil || entry.item.person != nil {
            HStack(spacing: 8) {
                if let planned {
                    Button {
                        Task { await model.performAction(for: entry) }
                    } label: {
                        Label(
                            planned.type == .reminder ? "Add reminder" : "Add to calendar",
                            systemImage: planned.type == .reminder ? "bell" : "calendar")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                if entry.item.person != nil {
                    Button {
                        model.emailItem(entry)
                    } label: {
                        Label("Email", systemImage: "envelope")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("HISTORY")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .kerning(1.2)
                Spacer()
                Button(role: .destructive, action: model.clearHistory) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
            ForEach(model.history) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.text).lineLimit(3).textSelection(.enabled)
                    HStack {
                        Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                        Text("·")
                        Text(entry.providerID)
                        Spacer()
                        Button {
                            model.copyToClipboard(entry.text)
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.borderless)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(cardBackground)
            }
        }
        .padding(.top, 20)
    }

    private var cardBackground: some View {
        #if os(macOS)
            let fill = Color(nsColor: .controlBackgroundColor)
        #else
            let fill = Color(uiColor: .secondarySystemBackground)
        #endif
        return RoundedRectangle(cornerRadius: 14)
            .fill(fill)
            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }
}
