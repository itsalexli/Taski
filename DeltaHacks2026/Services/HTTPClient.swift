import Foundation

protocol HTTPClient {
    func send(request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPClient {
    func send(request: URLRequest) async throws -> (Data, URLResponse) {
        try await data(for: request)
    }
}

extension URLResponse {
    var isSuccessfulHTTP: Bool {
        guard let http = self as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }
}
