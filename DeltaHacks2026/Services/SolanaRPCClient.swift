import Foundation

enum SolanaRPCError: Error, Equatable {
    case badURL
    case badStatus
    case invalidResponse(String)
    case rpc(String)
}

extension SolanaRPCError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .badURL: return "Invalid RPC URL"
        case .badStatus: return "RPC server returned an error status"
        case .invalidResponse(let detail): return detail
        case .rpc(let message): return message
        }
    }
}

/// Raw JSON-RPC calls to a Solana cluster. The SolanaSwift networking layer did not
/// work against devnet, so requests are built by hand here.
struct SolanaRPCClient {
    private let endpoint: String
    private let client: HTTPClient

    init(endpoint: String = "https://api.devnet.solana.com", client: HTTPClient = URLSession.shared) {
        self.endpoint = endpoint
        self.client = client
    }

    func getBalance(account: String) async throws -> UInt64 {
        let result: ValueResult<UInt64> = try await call(method: "getBalance", params: [account],
                                                         missing: "Invalid balance response")
        return result.value
    }

    func getLatestBlockhash() async throws -> String {
        let result: ValueResult<BlockhashValue> = try await call(method: "getLatestBlockhash", params: [],
                                                                 missing: "Invalid blockhash response")
        return result.value.blockhash
    }

    func sendTransaction(base64Transaction: String) async throws -> String {
        let options: [String: Any] = ["encoding": "base64", "skipPreflight": true]
        return try await call(method: "sendTransaction", params: [base64Transaction, options],
                              missing: "No signature returned")
    }

    func requestAirdrop(account: String, lamports: UInt64) async throws -> String {
        try await call(method: "requestAirdrop", params: [account, lamports],
                       missing: "No signature returned")
    }

    private func call<Result: Decodable>(method: String, params: [Any], missing: String) async throws -> Result {
        guard let url = URL(string: endpoint) else { throw SolanaRPCError.badURL }
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": method, "params": params]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await client.send(request: request)
        guard response.isSuccessfulHTTP else { throw SolanaRPCError.badStatus }

        let decoded: RPCResponse<Result>
        do {
            decoded = try JSONDecoder().decode(RPCResponse<Result>.self, from: data)
        } catch {
            throw SolanaRPCError.invalidResponse(missing)
        }
        if let error = decoded.error {
            throw SolanaRPCError.rpc(error.message ?? "Unknown error")
        }
        guard let result = decoded.result else { throw SolanaRPCError.invalidResponse(missing) }
        return result
    }
}

private struct RPCResponse<Result: Decodable>: Decodable {
    let result: Result?
    let error: RPCErrorBody?
}

private struct RPCErrorBody: Decodable {
    let message: String?
}

private struct ValueResult<Value: Decodable>: Decodable {
    let value: Value
}

private struct BlockhashValue: Decodable {
    let blockhash: String
}
