# Refactor Notes

Refactor of the Taski iOS app (Xcode project `DeltaHacks2026`) to the conventions in `CLAUDE.md`, with MVVM where it helps.

## 1. Audit (before any change)

Baseline: `xcodebuild build` succeeds on the iPhone 17 simulator with 4 warnings (3 deprecated `onChange(of:perform:)`, 1 unreachable `catch`). Deployment target is iOS 18.2, so `ObservableObject` is migrated to `@Observable`. No test target exists.

### Screen map

| Screen | View | State | Logic | Networking / services | Depends on |
|---|---|---|---|---|---|
| Root tab bar | `ContentView` | `@State selectedTab`, `@StateObject SolanaService`, home state mixed in | tab switching, reloads home data on tab change | owns `SolanaService` | every screen |
| Home | `ContentView.homeView` (computed property inside ContentView) | `tasks`, `userBalance` (unused), `depositAmount`, `showDepositAlert`, focus | USD to SOL conversion, deposit, loads `savedTasks` from UserDefaults | `solanaService.depositSOL` (fire and forget) | `TaskItem`, `InfiniteMarqueeView`, `TaskPreviewCard` |
| Marketplace | `TaskScreen` | 7 `@State` values, `Timer.publish` | bidding, price string parsing (x2 copies), expiry check every second, moves won tasks into `myTasks`, persistence | airdrop, refresh, `placeBid` | `TaskItem` (defined in this file), `TaskRow`, `AddTaskView` |
| Add Task (sheet) | `AddTaskView` | form fields, `showVaultError`, `isSaving` | vault validation, decimal input filter (copy 2), persistence of the whole marketplace list via `@Binding tasks` | `solanaService.createTask` | `TaskItem` |
| My Tasks | `MyTasksView` (project root, outside the app folder) | 9 `@State` values, `Timer.publish` | discard (writes marketplace list), payout amount parsing (copy 3), AI verification, persistence | `GeminiVerifier` (owned by the view), `solanaService.directPayout` | `TaskRow`, `ImagePicker` |
| Data | `DataScreen` | constant arrays | none | none | `PartyMemberCard`, `StatCard` |
| Services | `SolanaService` (project root), `GeminiVerifier`, `ImagePicker` | `@Published` balances, status | raw JSON-RPC, PDA derivation, tx signing | `URLSession.shared` hard-coded | SolanaSwift package |

Shared data flows through `UserDefaults` keys `savedTasks` (marketplace) and `myTasks` (won tasks). Every screen reads them in `onAppear`.

### CLAUDE.md violations by file

**DeltaHacks2026App.swift**: none.

**ContentView.swift**
- Home screen logic, deposit flow, persistence and focus all live in the root view (sec. 6 small views).
- `@StateObject` / `ObservableObject` (sec. 4).
- Magic numbers: `189.0` SOL price (x3), `teamId: 1`, `1250.00`, card sizes, marquee repeat count `10`, `3.0` seconds per card (sec. 2).
- Money as `Double` and `String(format:)` for display (sec. 2, sec. 6).
- Deprecated one-parameter `onChange`, `Alert(...)` API, `.foregroundColor`, `.cornerRadius` (sec. 6).
- Dead state: `userBalance` and `loadUserBalance()` write `UserDefaults["userBalance"]` but nothing reads it (sec. 15).
- `ForEach(Array(tasks.enumerated()), id: \.offset)` uses an index as id for Identifiable data (sec. 6).
- Funcs `navButton`, `loadPreviewTasks` not private (sec. 3). Narration comments, duplicated "Conversion Display" comment (sec. 15).

**TaskScreen.swift**
- `TaskItem` model defined in a view file; `price: String` holds either `"$3.00"` or `"0.05 SOL"` and is parsed in 3 places (sec. 2 money, sec. 5).
- `@ObservedObject` (sec. 4). `Timer.publish` instead of `.task(id:)`, keeps running in background (sec. 8).
- `import Combine` only for the timer.
- Unused `@Binding showTaskScreen` (always `.constant(true)`), unused `userBalance`.
- `getPriceComponents` duplicated in `TaskScreen` and `TaskRow`; `filterDecimalInput` duplicated in `TaskScreen` and `AddTaskView` (sec. 3 no duplicated logic).
- Functions without labels in Alex's code: `getPriceComponents(_:)`, `parsePriceToSol(_:)` (sec. 2). All helpers internal instead of private (sec. 3).
- Magic numbers `189.0`, `1_000_000_000`, `86400`, `teamId: 1`, `auctionDurationSeconds: 5` (sec. 2).
- `print` debugging, narration and leftover comments (`// MARK: ADDED PADDING HERE`, commented-out `dismiss()`) (sec. 15).
- `AddTaskView` mutates the parent's array through `@Binding` and saves it itself; the marketplace persistence logic is split across two views.
- `@Environment(\.dismiss) var dismiss` not private.
- `Task { ... await MainActor.run { } }` in a view where the closure is already on the main actor (sec. 9 simplicity).
- `isSaving` + `showVaultError` Bools instead of one status enum (sec. 5).
- `checkExpirations` uses a manual index loop where `filter` reads more clearly.

**MyTasksView.swift** (sits at project root, outside the `DeltaHacks2026` folder)
- `@ObservedObject`, owns its `GeminiVerifier` directly (no injection, sec. 12).
- `isVerifying` + `showVerificationError` + `verificationErrorMessage` instead of a status enum (sec. 5).
- `Timer.publish` only to refresh the countdown (sec. 8).
- Price parsing copy 3 in `completeTask`, magic `0.01` / `5.0` / `189.0` (sec. 2).
- Header, wallet badge, refresh button and processing overlay copy-pasted from `TaskScreen` (sec. 3).
- `discardTask(_:)` / `completeTask(_:)` use `_` labels (sec. 2). `processcapturedImage` naming.
- Unused `userBalance` / `loadUserBalance`.

**DataScreen.swift**
- `PartyMember.moneyEarned: Double`, displayed with `String(format:)` (sec. 2, sec. 6).
- Four copy-pasted `HStack` rows of `StatCard` where a data array plus a grid is clearer.
- `.foregroundColor`, magic sizes (minor).

**SolanaService.swift** (project root)
- `ObservableObject` / `@Published`, class not `final`, not `@MainActor` (sec. 3, sec. 4, sec. 10).
- `URLSession.shared` hard-coded, no protocol to mock (sec. 12).
- `URL(string:)!` force unwrap, `"team".data(using:)!` force unwraps (sec. 2).
- Fire-and-forget `Task { }` wrappers (`depositSOL`, `directPayout`, `placeBid`) that callers cannot await or cancel (sec. 9).
- Dead stubs: `finalizeAuction`, `markComplete`, `completeAndPayout`; unused param `auctionDurationSeconds` (sec. 15).
- `performDeposit` and `performDirectPayout` duplicate PDA derivation, instruction building, signing and sending (sec. 3).
- `Task.sleep(nanoseconds:)` instead of `Task.sleep(for:)`; magic `1_000_000_000`, `0.000001`, `1.5s`, `10` retries.
- Money as `Double` SOL (sec. 2).
- Many emoji `print` statements (sec. 15).

**GeminiVerifier.swift**
- Class not `final`, `URLSession.shared` hard-coded, no protocol (sec. 3, sec. 12).
- `fatalError` when `Secrets.plist` is missing (see bugs).
- `print` statements, unused `networkError` case.
- Takes `UIImage`, so anything that uses it must import UIKit.

**ImagePicker.swift**
- `sourceType` property is never used (the picker always chooses camera, else library).
- `Coordinator` not `final`, `init(_ parent:)` unlabelled (sec. 2, sec. 3).

**Project**
- `swift-algorithms` package is linked but never imported.
- `SolanaService.swift` and `MyTasksView.swift` live outside the app folder with manual file references, while everything else uses the synchronized folder.

### Real bugs

1. **Airdrop errors are swallowed.** `requestAirdrop` has an empty `catch { }` before the real `catch`, so the second one never runs (compiler warns "case will never be executed"). A failed airdrop never shows "Airdrop Failed" and nothing is logged.
2. **Data race on `keyPair` and published state.** `SolanaService.setupSolana()` writes `keyPair` from an unisolated `Task` while `@MainActor` methods read it. `placeBid` and `createTask` write `@Published` properties via `MainActor.run` from a background context; `SolanaService` itself has no isolation.
3. **No HTTP status check on Solana RPC.** `makeRPCCall` ignores the response status; a 429/500 surfaces only as a confusing JSON error.
4. **Double-submit window.** `depositSOL`, `directPayout` and `placeBid` launch untracked tasks and `isProcessing` is set only once the task starts running, so two quick taps can start two transactions. Nothing guards against a second deposit or payout while one is in flight.
5. **Crash when `Secrets.plist` is missing.** `GeminiVerifier.apiKey` calls `fatalError`. `Secrets.plist` is gitignored and was deleted from the repo, so a fresh clone crashes the moment a user taps "Verify & Complete".
6. **Discarded tasks bounce straight back.** `discardTask` moves a won task back into the marketplace with its past due date and `isUserLastBidder == true`. The marketplace's next expiry check sees an expired task won by the user and moves it right back into My Tasks, so "Discard" does nothing.
7. **Timers keep running in the background.** Both `Timer.publish` timers fire while the app is inactive (sec. 8). Not a correctness bug in practice, but it is wasted work and the lifecycle rule applies.
8. **Untracked verification task.** `processcapturedImage` starts a `Task` that is never stored; nothing prevents a second verification from starting.

### Looks more complicated than it needs to be

- Three copies of price-string parsing (`"$x"` vs `"x SOL"`). One `TaskPrice` enum fixes all of them.
- Two copies of the decimal input filter.
- Header, wallet badge, refresh button and processing overlay copy-pasted between Marketplace and My Tasks.
- `TaskItem` has a hand-written memberwise init only because of the custom decoder.
- `performDeposit` / `performDirectPayout` are 60 lines each and nearly identical.
- `ContentView` holds an `onAppear` plus an `onChange(selectedTab)` that do the same reload, though the home view is recreated on every tab switch anyway.
- `Timer.publish` + `onReceive` + `timeNow` state in two screens just to redraw a countdown; `TimelineView` does it in the row.
- `DataScreen` builds its grid by hand from 8 `StatCard` calls.

## 2. Plan

Order (simplest first, one concern per commit, build after every file):

1. Project: move root files into the synchronized app folder, drop the unused `swift-algorithms` package.
2. Services: `SolanaService` to `@MainActor @Observable final class` behind a `WalletServicing` protocol, `HTTPClient` injection, status checks, fix bugs 1 to 4. `GeminiVerifier` behind `TaskVerifying`, fix bug 5.
3. Models: `TaskItem` + `TaskPrice` (Decimal) in `Models/`, `TaskStoring` persistence protocol, shared constants.
4. Data screen (no MVVM, constant data).
5. Home screen (MVVM: async deposit, conversion logic).
6. My Tasks (MVVM: verification, payout, discard, persistence; fix bugs 6 to 8).
7. Marketplace + Add Task (MVVM: bidding, expiry, publishing).
8. Simplify pass (separate commit).
9. Unit test target + ViewModel tests with deterministic mocks.
10. Final checklist.

(Sections below are filled in at the end.)
