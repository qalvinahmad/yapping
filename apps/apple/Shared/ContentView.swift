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
                if !model.result.isEmpty {
                    resultCard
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
                        ? "Click to dictate"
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
        VStack(alignment: .leading, spacing: 10) {
            Text(model.result).textSelection(.enabled)
            Button {
                model.copyToClipboard(model.result)
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardBackground)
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
