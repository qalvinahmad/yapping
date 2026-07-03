import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// URLSession helpers that map failures onto the spec's error taxonomy.
enum HTTP {
    static func requestJSON(
        _ request: URLRequest,
        providerID: String
    ) async throws -> [String: Any] {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            if (error as? CancellationError) != nil {
                throw TranscriptionError.timeout(provider: providerID)
            }
            throw TranscriptionError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw TranscriptionError.invalidResponse("\(providerID) returned a non-HTTP response")
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            let detail = String(data: data.prefix(500), encoding: .utf8) ?? ""
            throw TranscriptionError.api(statusCode: http.statusCode, message: detail)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TranscriptionError.invalidResponse("\(providerID) returned unparseable JSON")
        }
        return json
    }

    static func requireText(_ value: Any?, providerID: String) throws -> String {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        else {
            throw TranscriptionError.invalidResponse(
                "\(providerID) response missing transcript text")
        }
        guard !text.isEmpty else {
            throw TranscriptionError.emptyTranscription(provider: providerID)
        }
        return text
    }
}

/// Minimal multipart/form-data body builder for the upload endpoints.
struct MultipartForm {
    let boundary = "yapping-\(UUID().uuidString)"
    private var body = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func addField(_ name: String, value: String) {
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
        body.append(Data("\(value)\r\n".utf8))
    }

    mutating func addFile(_ name: String, fileName: String, mimeType: String, data: Data) {
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(
            Data(
                "Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(fileName)\"\r\n"
                    .utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n".utf8))
    }

    func finalized() -> Data {
        var result = body
        result.append(Data("--\(boundary)--\r\n".utf8))
        return result
    }
}

/// OpenRouter input_audio accepts only wav or mp3.
func openRouterAudioFormat(_ mimeType: String) -> String {
    let normalized = mimeType.lowercased()
    return (normalized.contains("mp3") || normalized.contains("mpeg")) ? "mp3" : "wav"
}
