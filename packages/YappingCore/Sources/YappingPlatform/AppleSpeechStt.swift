#if canImport(Speech)
    import AVFoundation
    import Foundation
    import Speech
    import YappingCore

    /// Apple speech recognition — no API key.
    ///
    /// - macOS/iOS 26+ with the language model installed: fully on-device.
    /// - Otherwise `SFSpeechRecognizer`, which sends audio to Apple for languages
    ///   without on-device support. That service stops at about one minute, so
    ///   longer recordings are split at quiet moments.
    public struct AppleSpeechStt: SttProvider {
        public let id = "apple-speech"
        public let displayName = "Apple Speech"

        public init() {}

        public var isConfigured: Bool { true }

        public func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult {
            let started = Date()
            let locale = Self.locale(for: request.language)

            let url: URL
            var temporary: [URL] = []
            switch request.audio {
            case let .fileURL(fileURL, _, _):
                url = fileURL
            case let .data(data, fileName, _):
                url = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString + "-" + fileName)
                try data.write(to: url)
                temporary.append(url)
            }
            defer { temporary.forEach { try? FileManager.default.removeItem(at: $0) } }

            var text: String
            var model = "on-device"
            if await Self.onDeviceStatus(language: request.language) == .installed {
                text = try await Self.transcribeOnDevice(url, locale: locale)
            } else {
                guard await Self.requestPermission() else {
                    throw TranscriptionError.invalidResponse(
                        "Speech Recognition permission denied — enable it in Privacy & Security.")
                }
                guard let recognizer = SFSpeechRecognizer(locale: locale) else {
                    throw TranscriptionError.invalidResponse(
                        "Apple Speech does not support \(locale.identifier)")
                }
                let local = recognizer.supportsOnDeviceRecognition
                guard local || recognizer.isAvailable else {
                    throw TranscriptionError.network("Apple Speech is unavailable right now")
                }
                model = local ? "on-device" : "apple-server"
                let parts = local ? [url] : try AudioSplitter.split(url)
                temporary += parts.filter { $0 != url }
                var pieces: [String] = []
                for part in parts {
                    try Task.checkCancellation()
                    pieces.append(try await Self.recognize(part, with: recognizer, onDevice: local))
                }
                text = pieces.filter { !$0.isEmpty }.joined(separator: " ")
            }

            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                throw TranscriptionError.emptyTranscription(provider: displayName)
            }
            return TranscriptionResult(
                text: text, providerID: id, model: model,
                elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
        }

        /// "id" → id-ID, "auto" → the user's own language.
        public static func locale(for language: String) -> Locale {
            let regions = [
                "id": "id-ID", "en": "en-US", "ja": "ja-JP", "ko": "ko-KR", "zh": "zh-CN",
                "es": "es-ES", "fr": "fr-FR", "de": "de-DE",
            ]
            if language == "auto" {
                return Locale(identifier: Locale.preferredLanguages.first ?? "en-US")
            }
            return Locale(identifier: regions[language] ?? language)
        }

        public static func requestPermission() async -> Bool {
            if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization {
                    continuation.resume(returning: $0 == .authorized)
                }
            }
        }

        // MARK: On-device model

        public enum OnDeviceStatus: Sendable, Equatable {
            case unsupported, available, downloading, installed
        }

        public static func onDeviceStatus(language: String) async -> OnDeviceStatus {
            #if compiler(>=6.2)
                if #available(macOS 26, iOS 26, *) {
                    let locale = locale(for: language)
                    if await Engine.installed(for: locale) != nil { return .installed }
                    guard let engine = await Engine.supported(for: locale) else { return .unsupported }
                    switch await AssetInventory.status(forModules: [engine.module]) {
                    case .installed: return .installed
                    case .downloading: return .downloading
                    case .supported: return .available
                    default: return .unsupported
                    }
                }
            #endif
            return .unsupported
        }

        /// Download Apple's speech model for a language. Only call this when
        /// the user asked for it.
        public static func installOnDeviceModel(language: String) async throws {
            #if compiler(>=6.2)
                if #available(macOS 26, iOS 26, *),
                    let engine = await Engine.supported(for: locale(for: language))
                {
                    try await AssetInventory.assetInstallationRequest(supporting: [engine.module])?
                        .downloadAndInstall()
                }
            #endif
        }

        #if compiler(>=6.2)
            /// `SpeechTranscriber` is the better model but covers few languages;
            /// `DictationTranscriber` covers Indonesian and many more.
            @available(macOS 26, iOS 26, *)
            private enum Engine {
                case speech(SpeechTranscriber)
                case dictation(DictationTranscriber)

                var module: any SpeechModule {
                    switch self {
                    case let .speech(module): return module
                    case let .dictation(module): return module
                    }
                }

                /// `AssetInventory.status` says "supported" for models other apps
                /// installed, so the installed-locale lists are what counts.
                static func installed(for locale: Locale) async -> Engine? {
                    if let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale),
                        await SpeechTranscriber.installedLocales.contains(where: {
                            $0.identifier == match.identifier
                        })
                    {
                        return .speech(SpeechTranscriber(locale: match, preset: .transcription))
                    }
                    if let match = await DictationTranscriber.supportedLocale(equivalentTo: locale),
                        await DictationTranscriber.installedLocales.contains(where: {
                            $0.identifier == match.identifier
                        })
                    {
                        return .dictation(DictationTranscriber(locale: match, preset: .longDictation))
                    }
                    return nil
                }

                /// `SpeechTranscriber.supportedLocale` answers even for languages whose
                /// model it cannot install (Indonesian), so the asset status decides.
                static func supported(for locale: Locale) async -> Engine? {
                    if let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
                        let module = SpeechTranscriber(locale: match, preset: .transcription)
                        if await AssetInventory.status(forModules: [module]) != .unsupported {
                            return .speech(module)
                        }
                    }
                    if let match = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
                        return .dictation(DictationTranscriber(locale: match, preset: .longDictation))
                    }
                    return nil
                }

                func text() async throws -> String {
                    var text = ""
                    switch self {
                    case let .speech(module):
                        for try await result in module.results {
                            text += String(result.text.characters)
                        }
                    case let .dictation(module):
                        for try await result in module.results {
                            text += String(result.text.characters)
                        }
                    }
                    return text
                }
            }
        #endif

        private static func transcribeOnDevice(_ url: URL, locale: Locale) async throws -> String {
            #if compiler(>=6.2)
                if #available(macOS 26, iOS 26, *), let engine = await Engine.installed(for: locale) {
                    let analyzer = SpeechAnalyzer(modules: [engine.module])
                    let collected = Task { try await engine.text() }
                    do {
                        let file = try AVAudioFile(forReading: url)
                        if let end = try await analyzer.analyzeSequence(from: file) {
                            try await analyzer.finalizeAndFinish(through: end)
                        } else {
                            await analyzer.cancelAndFinishNow()
                        }
                        return try await collected.value
                    } catch {
                        collected.cancel()
                        await analyzer.cancelAndFinishNow()
                        throw error
                    }
                }
            #endif
            return ""
        }

        // MARK: SFSpeechRecognizer

        /// Holds the task so cancellation can reach it, and resumes exactly once.
        private final class Recognition: @unchecked Sendable {
            private let lock = NSLock()
            private var task: SFSpeechRecognitionTask?
            private var finished = false

            func finishOnce() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if finished { return false }
                finished = true
                return true
            }

            func hold(_ task: SFSpeechRecognitionTask) {
                lock.lock()
                defer { lock.unlock() }
                self.task = task
            }

            func cancel() {
                lock.lock()
                let task = self.task
                lock.unlock()
                task?.cancel()
            }
        }

        private static func recognize(
            _ url: URL, with recognizer: SFSpeechRecognizer, onDevice: Bool
        ) async throws -> String {
            let request = SFSpeechURLRecognitionRequest(url: url)
            request.shouldReportPartialResults = false
            request.requiresOnDeviceRecognition = onDevice
            request.addsPunctuation = true
            request.taskHint = .dictation
            let recognition = Recognition()
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    recognition.hold(
                        recognizer.recognitionTask(with: request) { result, error in
                            if let result, result.isFinal {
                                guard recognition.finishOnce() else { return }
                                continuation.resume(
                                    returning: result.bestTranscription.formattedString)
                            } else if let error {
                                guard recognition.finishOnce() else { return }
                                let detail = error as NSError
                                // 1110: no speech in this recording.
                                if detail.domain == "kAFAssistantErrorDomain", detail.code == 1110 {
                                    continuation.resume(returning: "")
                                } else {
                                    continuation.resume(
                                        throwing: TranscriptionError.network(
                                            error.localizedDescription))
                                }
                            }
                        })
                }
            } onCancel: {
                recognition.cancel()
            }
        }
    }
#endif
