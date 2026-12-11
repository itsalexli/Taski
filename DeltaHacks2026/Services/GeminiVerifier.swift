import Foundation

protocol TaskVerifying {
    /// Returns true when the photo shows the task as done.
    func verify(taskTitle: String, photoJPEG: Data) async throws -> Bool
}

enum VerificationError: Error, Equatable {
    case missingAPIKey
    case invalidURL
    case imageEncodingFailed
    case invalidResponse
    case apiError(String)
}

extension VerificationError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "GEMINI_API_KEY not found. Copy Secrets-Example.plist to Secrets.plist and add your key."
        case .invalidURL: return "Invalid API URL."
        case .imageEncodingFailed: return "Could not encode image."
        case .invalidResponse: return "Invalid response from AI server."
        case .apiError(let message): return "AI Error: \(message)"
        }
    }
}

/// Asks Gemini whether a photo proves a task was completed.
final class GeminiVerifier: TaskVerifying {
    private let client: HTTPClient
    private let apiKey: String?
    private let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent"

    /// Pass `apiKey` in tests; nil reads `GEMINI_API_KEY` from Secrets.plist at call time.
    init(client: HTTPClient = URLSession.shared, apiKey: String? = nil) {
        self.client = client
        self.apiKey = apiKey
    }

    func verify(taskTitle: String, photoJPEG: Data) async throws -> Bool {
        guard let key = apiKey ?? Self.bundledAPIKey() else { throw VerificationError.missingAPIKey }
        guard let url = URL(string: "\(endpoint)?key=\(key)") else { throw VerificationError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(makeRequestBody(taskTitle: taskTitle, photoJPEG: photoJPEG))

        let (data, response) = try await client.send(request: request)

        guard response.isSuccessfulHTTP else {
            if let message = try? JSONDecoder().decode(GeminiErrorResponse.self, from: data).error.message {
                throw VerificationError.apiError(message)
            }
            throw VerificationError.invalidResponse
        }

        guard let decoded = try? JSONDecoder().decode(GeminiResponse.self, from: data),
              let text = decoded.candidates.first?.content.parts.first?.text else {
            throw VerificationError.invalidResponse
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().contains("YES")
    }

    private func makeRequestBody(taskTitle: String, photoJPEG: Data) -> GeminiRequest {
        let prompt = """
        I will provide an image and a task description.
        Task: "\(taskTitle)"

        Analyze the image. Does it visually confirm that this specific task has been completed?
        Be strict. If the image is irrelevant, blurry, or doesn't show the result, say NO.

        Respond with ONLY one word: "YES" or "NO".
        """
        let parts = [
            GeminiRequest.Part(text: prompt, inlineData: nil),
            GeminiRequest.Part(text: nil, inlineData: .init(mimeType: "image/jpeg", data: photoJPEG.base64EncodedString()))
        ]
        return GeminiRequest(contents: [.init(parts: parts)])
    }

    private static func bundledAPIKey() -> String? {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let plist = NSDictionary(contentsOf: url) else { return nil }
        return plist["GEMINI_API_KEY"] as? String
    }
}

private struct GeminiRequest: Encodable {
    struct Content: Encodable { let parts: [Part] }

    struct Part: Encodable {
        let text: String?
        let inlineData: InlineData?

        enum CodingKeys: String, CodingKey {
            case text
            case inlineData = "inline_data"
        }
    }

    struct InlineData: Encodable {
        let mimeType: String
        let data: String

        enum CodingKeys: String, CodingKey {
            case mimeType = "mime_type"
            case data
        }
    }

    let contents: [Content]
}

private struct GeminiResponse: Decodable {
    struct Candidate: Decodable { let content: Content }
    struct Content: Decodable { let parts: [Part] }
    struct Part: Decodable { let text: String? }

    let candidates: [Candidate]
}

private struct GeminiErrorResponse: Decodable {
    struct Body: Decodable { let message: String }
    let error: Body
}
