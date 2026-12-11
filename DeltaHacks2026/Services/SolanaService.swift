import Foundation
import Observation
import SolanaSwift

/// The wallet and team vault the screens read from and act on.
@MainActor
protocol WalletServicing: AnyObject {
    var balanceLamports: UInt64 { get }
    var vaultBalanceLamports: UInt64 { get }
    var isProcessing: Bool { get }
    var statusMessage: String { get }

    func connect() async
    func refreshBalances() async
    func requestAirdrop(lamports: UInt64) async
    func deposit(lamports: UInt64, teamID: UInt64) async
    func payout(lamports: UInt64, teamID: UInt64) async
    func placeBid(lamports: UInt64, taskID: UInt64, teamID: UInt64) async
    func createTask(taskID: UInt64, rewardLamports: UInt64, teamID: UInt64) async -> Bool
}

extension WalletServicing {
    var balanceSOL: Decimal { Money.sol(lamports: balanceLamports) }
    var vaultBalanceSOL: Decimal { Money.sol(lamports: vaultBalanceLamports) }
}

@MainActor
@Observable
final class SolanaService: WalletServicing {
    private(set) var balanceLamports: UInt64 = 0
    private(set) var vaultBalanceLamports: UInt64 = 0
    private(set) var isProcessing = false
    private(set) var statusMessage = "Ready to connect"

    private let rpc: SolanaRPCClient
    private var keyPair: KeyPair?

    private let programID = "TrSvGRr4F3aVXvyGMKQWaWYwFHawWcDaiL5WqUL6DVU"
    /// Vault PDA of team 1, read for the vault balance display.
    private let teamVaultAddress = "5vBDkRZUZoGDTMNgzZMdHjtNSqFjox89zJLoeCxrF2Kh"
    private let maxBalancePolls = 10
    private let balancePollInterval: Duration = .milliseconds(1500)
    private let bidStubDelay: Duration = .milliseconds(500)
    private let createTaskStubDelay: Duration = .seconds(1)

    /// Devnet-only demo wallet, already public in the git history. Kept in code so the
    /// hackathon demo keeps working; see REFACTOR_NOTES.md (skipped items).
    private static let demoSecretKey: [UInt8] = [146, 86, 159, 181, 4, 99, 163, 205, 167, 151, 42, 87, 98, 155, 156, 128, 147, 66, 107, 236, 179, 15, 4, 21, 222, 110, 129, 152, 213, 64, 18, 248, 193, 229, 132, 86, 10, 231, 233, 6, 175, 101, 4, 202, 92, 87, 11, 200, 43, 88, 39, 46, 133, 24, 55, 128, 169, 17, 220, 172, 152, 73, 222, 46]

    init(rpc: SolanaRPCClient = SolanaRPCClient()) {
        self.rpc = rpc
    }

    func connect() async {
        guard keyPair == nil else { return }
        do {
            keyPair = try KeyPair(secretKey: Data(Self.demoSecretKey))
            await refreshBalances()
        } catch {
            statusMessage = "Wallet Error"
        }
    }

    func refreshBalances() async {
        await loadBalances(updatesStatus: true)
    }

    func requestAirdrop(lamports: UInt64) async {
        guard let keyPair, !isProcessing else { return }
        let startingBalance = balanceLamports
        isProcessing = true
        statusMessage = "Requesting Airdrop..."
        do {
            _ = try await rpc.requestAirdrop(account: keyPair.publicKey.base58EncodedString, lamports: lamports)
            await pollBalancesUntilChange(oldBalance: startingBalance, oldVaultBalance: nil)
            statusMessage = "Funds Received!"
        } catch {
            statusMessage = "Airdrop Failed: \(error.localizedDescription)"
        }
        isProcessing = false
    }

    func deposit(lamports: UInt64, teamID: UInt64) async {
        await runVaultTransfer(kind: .deposit, lamports: lamports, teamID: teamID)
    }

    func payout(lamports: UInt64, teamID: UInt64) async {
        await runVaultTransfer(kind: .payout, lamports: lamports, teamID: teamID)
    }

    /// Local stub: the on-chain bid instruction is not wired up yet.
    func placeBid(lamports: UInt64, taskID: UInt64, teamID: UInt64) async {
        guard !isProcessing else { return }
        isProcessing = true
        statusMessage = "Placing Bid..."
        try? await Task.sleep(for: bidStubDelay)
        statusMessage = "Bid Placed! (Demo)"
        isProcessing = false
    }

    /// Local stub: the on-chain create instruction is not wired up yet.
    func createTask(taskID: UInt64, rewardLamports: UInt64, teamID: UInt64) async -> Bool {
        guard !isProcessing else { return false }
        isProcessing = true
        statusMessage = "Creating Task..."
        try? await Task.sleep(for: createTaskStubDelay)
        statusMessage = "Task Created! (Demo)"
        isProcessing = false
        return true
    }

    // MARK: - Private

    private func loadBalances(updatesStatus: Bool) async {
        guard let keyPair else { return }
        do {
            balanceLamports = try await rpc.getBalance(account: keyPair.publicKey.base58EncodedString)
            vaultBalanceLamports = try await rpc.getBalance(account: teamVaultAddress)
            if updatesStatus { statusMessage = "Connected" }
        } catch {
            if updatesStatus { statusMessage = "Balance Error" }
        }
    }

    /// A confirmed transaction shows up as a balance change, so poll until one appears.
    private func pollBalancesUntilChange(oldBalance: UInt64, oldVaultBalance: UInt64?) async {
        statusMessage = "Processing..."
        for attempt in 1...maxBalancePolls {
            await loadBalances(updatesStatus: false)
            let walletChanged = balanceLamports != oldBalance
            let vaultChanged = oldVaultBalance.map { vaultBalanceLamports != $0 } ?? false
            guard !walletChanged, !vaultChanged, attempt < maxBalancePolls else { return }

            try? await Task.sleep(for: balancePollInterval)
            guard !Task.isCancelled else { return }
        }
    }

    private func runVaultTransfer(kind: VaultTransfer, lamports: UInt64, teamID: UInt64) async {
        guard let keyPair, !isProcessing else { return }
        let startingBalance = balanceLamports
        let startingVaultBalance = vaultBalanceLamports
        isProcessing = true
        statusMessage = kind.progressMessage
        do {
            let instruction = try vaultInstruction(kind: kind, keyPair: keyPair, lamports: lamports, teamID: teamID)
            try await signAndSend(instruction: instruction, keyPair: keyPair)
            await pollBalancesUntilChange(
                oldBalance: startingBalance,
                oldVaultBalance: kind == .deposit ? startingVaultBalance : nil
            )
            statusMessage = kind.successMessage
        } catch {
            statusMessage = "\(kind.failurePrefix): \(error.localizedDescription)"
        }
        isProcessing = false
    }

    /// Deposit and payout use the same accounts; only the discriminator and whether our
    /// wallet signs as the funder differ.
    private func vaultInstruction(kind: VaultTransfer, keyPair: KeyPair, lamports: UInt64,
                                  teamID: UInt64) throws -> TransactionInstruction {
        let programKey = try PublicKey(string: programID)
        let teamIDBytes = withUnsafeBytes(of: teamID.littleEndian) { Data($0) }
        let (teamPDA, _) = try PublicKey.findProgramAddress(
            seeds: [Data("team".utf8), keyPair.publicKey.data, teamIDBytes],
            programId: programKey
        )
        let (vaultPDA, _) = try PublicKey.findProgramAddress(
            seeds: [Data("vault".utf8), teamPDA.data],
            programId: programKey
        )

        var data = kind.discriminator
        data.append(contentsOf: withUnsafeBytes(of: lamports.littleEndian) { Array($0) })

        return TransactionInstruction(
            keys: [
                AccountMeta(publicKey: teamPDA, isSigner: false, isWritable: false),
                AccountMeta(publicKey: vaultPDA, isSigner: false, isWritable: true),
                AccountMeta(publicKey: keyPair.publicKey, isSigner: kind == .deposit, isWritable: true),
                AccountMeta(publicKey: keyPair.publicKey, isSigner: true, isWritable: false),
                AccountMeta(publicKey: SystemProgram.id, isSigner: false, isWritable: false)
            ],
            programId: programKey,
            data: data
        )
    }

    private func signAndSend(instruction: TransactionInstruction, keyPair: KeyPair) async throws {
        let blockhash = try await rpc.getLatestBlockhash()
        var transaction = Transaction(
            instructions: [instruction],
            recentBlockhash: blockhash,
            feePayer: keyPair.publicKey
        )
        try transaction.sign(signers: [keyPair])
        let serialized = try transaction.serialize()
        _ = try await rpc.sendTransaction(base64Transaction: serialized.base64EncodedString())
    }
}

private enum VaultTransfer {
    case deposit
    case payout

    var discriminator: [UInt8] {
        switch self {
        case .deposit: return [242, 35, 198, 137, 82, 225, 242, 182]
        case .payout: return [149, 140, 194, 236, 174, 189, 6, 239]
        }
    }

    var progressMessage: String {
        switch self {
        case .deposit: return "Depositing..."
        case .payout: return "Processing Payout..."
        }
    }

    var successMessage: String {
        switch self {
        case .deposit: return "Deposit Complete!"
        case .payout: return "Payout Complete!"
        }
    }

    var failurePrefix: String {
        switch self {
        case .deposit: return "Deposit Failed"
        case .payout: return "Payout Failed"
        }
    }
}
