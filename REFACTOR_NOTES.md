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


## 3. Result

The project builds with zero warnings from project sources (clean build, iPhone 17 simulator, iOS 18.2 deployment target) and all 68 unit tests pass. The suite was also run 10 times in a row (680 executions) with no failures. Nothing was pushed.

### Final folder structure

```
DeltaHacks2026/
  DeltaHacks2026App.swift
  Models/
    Countdown.swift            countdown text for task rows
    Money.swift                USD/SOL/lamport math (Decimal), input parsing and filter, format styles
    TaskItem.swift             TaskItem, TaskPrice, AppConfig.teamID
  Services/
    HTTPClient.swift           protocol + URLSession conformance + status helper
    SolanaRPCClient.swift      raw JSON-RPC calls (injected HTTPClient, Codable responses)
    SolanaService.swift        WalletServicing protocol + @MainActor @Observable implementation
    GeminiVerifier.swift       TaskVerifying protocol + Gemini implementation
    TaskStore.swift            TaskStoring protocol + UserDefaults implementation
    UIImage+Verification.swift photo resize and JPEG encoding
  ViewModels/
    HomeViewModel.swift
    MyTasksViewModel.swift
    MarketplaceViewModel.swift
  Views/
    ContentView.swift          tab container, owns the wallet
    HomeView.swift
    MyTasksView.swift
    MarketplaceView.swift
    AddTaskView.swift
    DataScreen.swift
    Components/
      AmountField, ImagePicker, ScreenHeader, SolBalanceText, TabBarSpacer,
      TaskMarquee, TaskRow (+ TaskPriceBadge), WalletHeaderControls
      (WalletBadge, RefreshButton, ProcessingOverlay)
DeltaHacks2026Tests/
  Mocks.swift, HomeViewModelTests.swift, MyTasksViewModelTests.swift,
  MarketplaceViewModelTests.swift, ModelAndServiceTests.swift
DeltaHacks2026.xcodeproj/xcshareddata/xcschemes/DeltaHacks2026.xcscheme  (new shared scheme with a test action)
```

### MVVM decision per screen

| Screen | Decision | Reason |
|---|---|---|
| Root tab container (`ContentView`) | Not converted | Holds only the selected tab and owns the wallet. A ViewModel would wrap one enum. |
| Home | **Converted** (`HomeViewModel`) | Async deposit, USD to SOL conversion and persistence reads; all worth unit testing. |
| My Tasks | **Converted** (`MyTasksViewModel`) | AI verification, payout, discard, persistence and a three-state verification flow. |
| Marketplace | **Converted** (`MarketplaceViewModel`) | Bidding rules, expiry, persistence and publishing. |
| Add Task (sheet) | Not converted on its own; publishes through `MarketplaceViewModel.publishTask` | Its only logic (vault check, on-chain create, listing) changes the marketplace list, so it belongs to that ViewModel. A separate ViewModel would need a callback or a shared list just to pass data back. The sheet keeps only its form draft and a private status enum. |
| Data | Not converted | Constant demo data; a ViewModel would only pass it through. |

The screen views take `init(wallet:)` and create their ViewModel with `State(initialValue:)` instead of `@State private var viewModel = XViewModel()`, because each ViewModel needs the one shared wallet.

### Converted screens: files and public API

**Home**: `ViewModels/HomeViewModel.swift`, `Views/HomeView.swift`, `Views/Components/TaskMarquee.swift`, `Views/Components/SolBalanceText.swift`
```swift
init(wallet: any WalletServicing, store: TaskStoring = UserDefaultsTaskStore())
private(set) var previewTasks: [TaskItem]
var depositText: String               // bound to the amount field
var isShowingDepositAlert: Bool       // bound to the alert
var walletBalanceSOL: Decimal { get }
var vaultBalanceSOL: Decimal { get }
var isProcessing: Bool { get }
var statusMessage: String { get }
var depositUSD: Decimal { get }
var depositSOL: Decimal { get }
func loadPreviewTasks()
@discardableResult func deposit() -> Bool
```

**My Tasks**: `ViewModels/MyTasksViewModel.swift`, `Views/MyTasksView.swift`, `Views/Components/TaskRow.swift`, `Views/Components/WalletHeaderControls.swift`, `Views/Components/ImagePicker.swift`
```swift
enum VerificationStatus: Equatable { case idle, verifying, failed(String) }
init(wallet: any WalletServicing, verifier: TaskVerifying = GeminiVerifier(), store: TaskStoring = UserDefaultsTaskStore())
private(set) var tasks: [TaskItem]
private(set) var selectedTask: TaskItem?
private(set) var verificationStatus: VerificationStatus
var walletBalanceSOL: Decimal { get }
var isProcessing: Bool { get }
var statusMessage: String { get }
var isVerifying: Bool { get }
var verificationFailureMessage: String? { get }
func loadTasks()
func refreshBalances() async
func select(task: TaskItem)
func closeSelection()
func discardSelectedTask()
func verifySelectedTask(photoJPEG: Data?)
func dismissVerificationFailure()
```

**Marketplace + Add Task**: `ViewModels/MarketplaceViewModel.swift`, `Views/MarketplaceView.swift` (was `TaskScreen.swift`), `Views/AddTaskView.swift`, `Views/Components/AmountField.swift`
```swift
enum PublishResult: Equatable { case published, insufficientVault, failed }
init(wallet: any WalletServicing, store: TaskStoring = UserDefaultsTaskStore(), clock: @escaping () -> Date = Date.init)
private(set) var tasks: [TaskItem]
private(set) var selectedTask: TaskItem?
private(set) var showsBidError: Bool
var bidText: String                   // bound to the bid field, filtered on set
var walletBalanceSOL: Decimal { get }
var isProcessing: Bool { get }
var statusMessage: String { get }
var bidUSD: Decimal? { get }
func loadTasks()
func refreshBalances() async
func requestAirdrop(sol: Decimal) async
func select(task: TaskItem)
func closeSelection()
func placeBid()
func removeExpiredTasks(now: Date)
func publishTask(title: String, priceUSD: Decimal, dueDate: Date) async -> PublishResult
```

### Bugs fixed

| # | Bug | Fix | Commit |
|---|---|---|---|
| 1 | Airdrop failures were swallowed by an empty `catch {}`; "Airdrop Failed" never showed. | Single `catch` sets the failure status. | ebc8b23 |
| 2 | `keyPair` written from an unisolated `Task` while main-actor code read it; `@Published` writes from background contexts. | `SolanaService` is `@MainActor`; the wallet connects in `.task` instead of a fire-and-forget `Task` in `init`. | ebc8b23 |
| 3 | RPC responses never checked the HTTP status. | `SolanaRPCClient` throws `badStatus` for non-2xx. | ebc8b23 |
| 4 | Double-submit: deposit, payout, bid and create launched untracked tasks, and `isProcessing` was set late. | Wallet operations return early while one is in flight; ViewModels store their task and refuse a second start. | ebc8b23, 8eddd54, e85dfd9 |
| 5 | `fatalError` when `Secrets.plist` is missing (it is gitignored, so every fresh clone crashed on "Verify & Complete"). | Throws `VerificationError.missingAPIKey`, shown in the existing failure alert. | ebc8b23 |
| 6 | "Discard" on a won task did nothing: the task went back to the marketplace still flagged as won and expired, so the next expiry check moved it straight back. | Discard clears `isUserLastBidder`. The task then leaves the marketplace at the next expiry check, because its due date has passed (see judgment calls). | 7693b84 |
| 7 | Both countdown timers kept firing in the background. | Rows use `TimelineView`; the marketplace expiry loop runs in `.task(id: scenePhase == .active)`. | 7693b84, e85dfd9 |
| 8 | Verification `Task` was never stored, so a second verification could start. | Stored `verificationTask`, guarded. | 7693b84 |
| 9 | Balance polling slept 1.5 s after its final attempt. | No sleep after the last poll. | 0e94778 |
| 10 | (Regression I introduced in 8eddd54, caught in the simulator) The home marquee widened the whole screen once preview tasks existed. | Restored the original `GeometryReader`, now with a comment saying why it is there. | 728562d |
| 11 | (Regression I introduced, caught in the simulator) `Text(_:format:)` showed "US$" in non-US regions. | Money is formatted to a `String` with an en_US style, matching the old fixed `"$%.2f"`. | 728562d |

### Simplifications

Line counts are approximate (from the diffs).

| Before | After | Lines removed |
|---|---|---|
| Price strings parsed in 3 places (`getPriceComponents` x2, `parsePriceToSol`, `completeTask`) | One `TaskPrice` enum (Decimal) that still reads and writes the stored strings | ~55 |
| Decimal input filter copied in `TaskScreen` and `AddTaskView` | `Money.filterAmountInput(text:)`, now idempotent | ~15 |
| Header, wallet badge, refresh button and processing overlay copy-pasted in two screens | `ScreenHeader`, `WalletBadge`, `RefreshButton`, `ProcessingOverlay` | ~70 |
| `performDeposit` and `performDirectPayout`, ~60 lines each, nearly identical | One `runVaultTransfer(kind:)` + `vaultInstruction` + private `VaultTransfer` enum | ~55 |
| Dead stubs `finalizeAuction`, `markComplete`, `completeAndPayout`, unused `auctionDurationSeconds` | Removed | ~20 |
| Dead `userBalance` / `loadUserBalance()` in three views (wrote `UserDefaults["userBalance"]`, never read) | Removed | ~30 |
| `Timer.publish` + `onReceive` + `timeNow` state in two screens | `TimelineView` in the row, `.task(id:)` loop for expiry | ~10 |
| Unused `@Binding showTaskScreen`, `import Combine`, `ImagePicker.sourceType` | Removed | ~5 |
| `isSaving` + `showVaultError` Bools | `FormStatus` enum in `AddTaskView` | ~2 |
| `isVerifying` + `showVerificationError` + `verificationErrorMessage` | `VerificationStatus` enum | ~5 |
| Hand-built grid of 8 `StatCard` calls in 4 `HStack`s | `stats` array + `LazyVGrid` | ~14 |
| `onAppear` + `onChange(selectedTab)` doing the same reload | `HomeView.onAppear` only (the view is recreated on every tab switch) | ~8 |
| `navButton` called 4 times with index ints | `AppTab` enum + `ForEach` | ~6 |
| Manual index loop in `checkExpirations` | `filter` + `removeAll(where:)` | ~15 |
| Hand-written JSONSerialization parsing for Solana and Gemini responses | Small `Decodable` structs | ~10 |
| `TaskItem.biddingDate`: written, never read | Removed (old saves still decode) | ~6 |
| `DeltaHacks2026/Info.plist` holding an empty `CFBundleURLTypes` entry, plus its exception set in the project | Removed; the target generates its plist (camera usage string still present, verified) | ~20 |
| Unused `swift-algorithms` package | Removed from project and `Package.resolved` | ~25 (project files) |
| Nested `VStack`/`HStack`/`Spacer` to pin the add button | `.frame(..., alignment: .bottomTrailing)` | ~6 |
| Long view bodies (bid popup ~90 lines, task popup ~75) | Split into `header`, `priceAndBalance`, `buttons`, `analyzingBanner` | 0 (readability) |

App Swift code went from 2,245 to 2,437 lines. The increase comes from protocols, error enums, Codable response types and one-file-per-component headers that did not exist before. The duplicated logic is gone. Tests add 1,014 lines.

### Tests added (68, all passing)

- `HomeViewModelTests` (9): deposit conversion and input reset, empty/zero/invalid input, second deposit while one is in flight, deposit allowed again afterwards, fixed rate, preview loading, balances from lamports.
- `MyTasksViewModelTests` (16): demo seeding (nil and empty), saved tasks, verified photo pays out and removes, rejection message, verifier error, missing photo, no selection, second verification while in flight, cannot close or discard while verifying, payout cap above 5 SOL, exactly 5 SOL paid in full, dismissing the failure, discard flow, discarded task not pulled back by expiry, refresh.
- `MarketplaceViewModelTests` (18): seeding, empty save not reseeded, bid success (price, flag, save, wallet call), SOL-priced bid compared in USD, bid equal to price rejected with nothing changed, empty bid, task without chain id, selection resets input, bid text filter, expiry moves wins and drops losses, no duplicate wins, nothing expired saves nothing, due-exactly-now not expired, publish success, insufficient vault, exactly-at-vault allowed, failed create, airdrop conversion.
- `ModelAndServiceTests` (25): `Money` (lamport rounding, parsing, exact decimals, filter idempotence), `TaskPrice` (stored text, parsing, conversion, digits), `TaskItem` legacy decoding and round trip, `Countdown`, `SolanaRPCClient` (success, 500, RPC error, bad shape), `GeminiVerifier` (yes, no, API error, error without message, no candidates, request shape), `UserDefaultsTaskStore`.

Mocks (`MockWallet`, `MockVerifier`, `InMemoryTaskStore`, `MockHTTPClient`) are scripted, return immediately and record every call. `MockWallet` and `MockVerifier` can hold a call open, so the "call arrives while work is in flight" tests are deterministic.

Results: `xcodebuild test` → `Executed 68 tests, with 0 failures`. Repeat run with `-test-iterations 10 -run-tests-until-failure` → `Executed 680 tests, with 0 failures`.

### Judgment calls

- **Behaviour changes, all small and deliberate:**
  - Money now uses grouping separators: `$1,450.75` where the old `"$%.2f"` showed `$1450.75`. The `$` sign and `.` decimal are pinned to en_US, so nothing else changes by region.
  - The keyboard "Done" button now appears only on the home screen. It could only ever unfocus the home amount field.
  - After a successful verification the popup closes without the spring animation. The close now happens inside the ViewModel after an async call.
  - Removed the debug `print`s, so transaction signatures are no longer logged.
  - While another wallet operation is running, `createTask` returns false. The sheet then closes without listing the task, the same as any other create failure. Before, two operations could overlap.
- **Kept as is, though it looks unintended:** My Tasks reseeds the on-chain demo task whenever the list is empty. Completing it therefore pays out 0.001 SOL again next time. That is existing demo behaviour.
- **Kept as is:** a bid on a task that expired while its popup was open still calls the (stubbed) wallet. A failed on-chain create still closes the sheet.
- **Discard semantics (bug 6):** the discarded task loses the winner flag, so it leaves the marketplace at the next expiry check instead of bouncing back. Re-opening bidding would need a new due date, which is a product decision.
- **No `Task.isCancelled` checks inside `SolanaService` operations.** Nothing ever cancels them. A check that returned early would leave `isProcessing` stuck at true. The balance poll does check after its sleep.
- **No cancellation check after `createTask` in `publishTask`.** Once the on-chain call succeeded, the task must be listed or the funded on-chain task would be orphaned (commented in code).
- **Strong `self` in ViewModel `Task`s.** Each task finishes a user action (deposit, verification and payout, bid), then clears its own stored reference, so the temporary cycle ends. A tab switch should not cancel a payout halfway.
- **Refresh and airdrop buttons start untracked `Task`s.** Refresh is idempotent. Airdrop is guarded by the wallet's in-flight check.
- **Layout literals stay inline** (paddings, font sizes, corner radii). Naming each would hurt readability. Behaviour numbers are all named: SOL price, lamports per SOL, team id, poll count and interval, payout cap, demo durations, airdrop amount.
- **Decimal construction:** production code uses `Decimal(units:scale:)` because float literals go through `Double`. They were exact on this machine's Foundation, but that is not guaranteed on the iOS 18 runtime.
- **Swift language mode stays 5.0.** Moving to Swift 6 strict concurrency is a separate change.
- **Test target and shared scheme were added by editing `project.pbxproj` by hand.** Both build and run from `xcodebuild`.
- **UI checks:** each tab was checked in the iPhone 17 simulator with `simctl` screenshots, using a temporary start tab that was never committed. Interactive flows (camera, bidding, deposit, publishing) are covered by the ViewModel tests rather than UI taps.

### Skipped, and why

- **Hard-coded devnet wallet secret key** in `SolanaService` (`demoSecretKey`). CLAUDE.md says secrets belong in the Keychain. It is a devnet-only demo key that is already public in git history, and moving it would break the demo for anyone without a provisioning step. It is named and commented as such. Recommendation: rotate it, then load it from Keychain or `Secrets.plist`.
- **The on-chain bid and create instructions are still stubs**, as before. Implementing them is a feature, not a refactor.
- **No unit tests for `SolanaService` signing and sending.** They need a real keypair and network. Its RPC layer is tested through `SolanaRPCClient`, and its callers through `MockWallet`.
- **The `taskfi_escrow` Anchor program** (Rust and TypeScript) is out of scope for this iOS refactor.

### Final review checklist

**Async**

| Item | Result |
|---|---|
| Every long-running task is stored and cancelled before a new one starts | Pass. Deposit, verification and bid tasks are stored and guarded; wallet operations refuse overlap. Refresh is untracked on purpose (idempotent, see judgment calls). |
| No `while true`; `guard !Task.isCancelled` after every `await` before state changes | Pass with reason. No `while true`. Checks are in the expiry loop, the balance poll and the verification flow. `SolanaService` operations and `publishTask` skip them on purpose (see judgment calls). |
| Every `.task(id:)` has a guard and its id includes every input | Pass. One `.task(id: scenePhase == .active)` with a guard; scene phase is its only input. |
| No `await` on a callback function; no async body wrapped in `Task {}` | Pass |
| No background callback writes UI state; `[weak self]` where class + escaping + self | Pass with reason. Every state owner is `@MainActor`. `ImagePicker` delegate callbacks arrive on main. ViewModel `Task`s keep `self` strong on purpose (see judgment calls). |
| Retry loops return true/false correctly, start at 1, no sleep after last try | Pass (balance poll fixed in 0e94778) |
| Every continuation resumes exactly once on every path | Pass. Only the test mocks use continuations, and every test that holds one releases it. |
| Work pauses when `scenePhase` leaves `.active` | Pass. The expiry loop stops; `TimelineView` does not tick in the background. |
| Shared mutable state is isolated | Pass. `SolanaService` and all ViewModels are `@MainActor`. |

**Swift and SwiftUI**

| Item | Result |
|---|---|
| Argument labels everywhere; no `_` labels | Pass. The only `_` labels are UIKit delegate and representable requirements. |
| No shadowing | Pass |
| Structs in arrays changed via `items[index]` | Pass |
| No id used as an index | Pass. `ForEach(..., id: \.offset)` was removed. |
| No `@State` model in a child; `@Binding` vs `@Bindable` by `$` | Pass. ViewModels are created only by the screen view that owns them. `AddTaskView` gets `let viewModel`; popups get data, closures and a `@Binding` for the one bound field. |
| No loose views in `body`; `ForEach` over plain values has `id: \.self` | Pass |
| `[UUID: Task<Void, Never>]`, never `[UUID: Task?]` | N/A (no per-item task dictionaries) |
| `final` classes, `private` helpers, `private(set)` for owner-only state | Pass |
| No magic numbers; no types named `Timer`/`Task`/etc. | Pass with reason (layout literals inline, see judgment calls). No conflicting type names. |
| Doubles displayed with a format style; money in `Decimal` | Pass. All money is `Decimal` or lamports; the countdown formats integers. |
| Dependencies injected through protocols; tests use deterministic mocks | Pass |
| Project builds, tests pass, no em dashes | Pass. Clean build with zero project warnings, 68/68 tests, no em dashes in code, docs or commit messages. |
