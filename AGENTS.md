# Repository Guidelines

Native macOS developer toolbox ("htools") — a DevToys / it-tools analogue built as a **SwiftUI app with zero WebView**. The whole point of the project is low resident memory and no dropped frames; most conventions below exist to serve that.

## Project Overview

- **Purpose:** 22 offline developer utilities (Base64, hashes, JWT, JWT/HMAC, QR, UUID, JSON/YAML, regex, CIDR, chmod, percentage, text diff/statistics, Lorem Ipsum, HTTP status, URL parsing, datetime) in one native macOS app.
- **Two build units, strictly layered:**
  - `htools/` — SwiftUI app target. Views, state, registry. Must stay *thin*: no algorithms.
  - `HLogic/` — standalone Swift package (library, `.macOS(.v15)`), **pure logic, no AppKit/SwiftUI**. Every algorithm lives here so it can be tested with `swift test` in ~0.15 s.
- **No third-party dependencies anywhere.** Not in `Package.swift`, not in the Xcode project. System frameworks only: Foundation, CryptoKit, CoreImage (QR only).

## Architecture & Data Flow

### The five design mechanisms (referred to as M1–M7 in `2026-08-04_200338-htools-swift-toolkit.md`)

| | Mechanism | Where |
|---|---|---|
| M1 | No WebView — native SwiftUI/AppKit only | whole app |
| M2 | Lazy tool views via `ToolDefinition.factory` | `htools/Core/ToolDefinition.swift`, `htools/UI/ToolHostView.swift` |
| M3 | Pure logic extracted to `HLogic` | `HLogic/Sources/` |
| M4 | 200 ms debounce + `Task.detached` for large input | tool models |
| M5 | `@Observable` instead of `ObservableObject` (zero Combine) | `AppState`, tool models |
| M6 | Static enumerated data (`enum: CaseIterable`) for tables | `HLogic/Net/HttpStatus.swift` |
| M7 | Measurable memory baseline (`footprint`, `ps -o rss`) | `P0-验收清单.md` |

### Data flow

```
AppState (selection/search/pins, @Observable, UserDefaults-backed pins)
  └─ SidebarView  → reads ToolRegistry metadata only, NEVER calls factory
  └─ ContentView  → NavigationSplitView: sidebar | NavigationStack
        └─ ToolHostView(tool:)  → renders chrome, then tool.factory()    ← the one lazy call site
              └─ <Feature>Tool (SwiftUI View, owns @State / @Observable model)
                    ├─ 200 ms debounce → compute()
                    ├─ small input  → main actor → HLogic.<Type>.method(...)
                    └─ large input  → Task.detached → HLogic (nonisolated static) → await MainActor.run { … }
                          → output: String / errorMessage: String?  → OutputSection / red caption
```

### Rules that are load-bearing — do not break

1. **The factory is called exactly once per selection, in `ToolHostView.body`.** Sidebar rows must only read `name`/`icon`. Retaining a tool view or hoisting `factory()` higher destroys M2 (memory returns to baseline only because the view and its `@State` die with the selection change).
2. **All logic belongs in `HLogic`.** Tools may format for display (`String(format: "%.2f %%", …)`), nothing more.
3. **`HLogic` must not import AppKit/SwiftUI.** It may import Foundation, CryptoKit, CoreImage.
4. **Compute off the main actor must be `nonisolated`.** Tool models are `@MainActor`; the pure function that the detached task calls is `nonisolated private static func compute(...) -> (String, String?)`.
5. **No `@StateObject`/`ObservableObject`.** Use `@Observable` + `@State`/`@Bindable`/`@Environment`.
6. **Never emit a second registry convention.** All tool registration happens in `ToolRegistry` only; tool files import `SwiftUI` + `HLogic` and nothing else.

## Key Directories

| Path | Purpose |
|---|---|
| `htools/` | App target root. **File-system-synchronized group: any new `.swift` file here is compiled automatically — no pbxproj edit.** |
| `htools/Core/` | `ToolDefinition` + `ToolCategory` (metadata model), `ToolRegistry` (the catalog) |
| `htools/App/AppState.swift` | Global `@Observable` state: `selectedTool`, `searchText`, `pinnedToolIDs` |
| `htools/UI/` | `SidebarView`, `ToolHostView`; `UI/Components/SharedComponents.swift` holds `CardBackground`, `InputTextEditor`, `OutputSection`, `CopyableValueRow`, `copyToPasteboard()` |
| `htools/Tools/<Group>/` | 22 tool screens, one file each (`Converters`, `Crypto`, `Formatters`, `Math`, `Network`, `Text`) |
| `htools/Assets.xcassets/AppIcon.appiconset/` | 10 PNGs **generated** by `scripts/generate_icon.py`; `Contents.json` is rewritten on each run |
| `HLogic/Sources/HLogic/<Area>/` | 23 pure-logic files in `Convert`, `Crypto`, `Dev`, `Format`, `Math`, `Net`, `Support`, `Text` |
| `HLogic/Tests/HLogicTests/` | 23 XCTest files mirroring the source tree + `SmokeTests.swift` (126 tests) |
| `scripts/package.sh` | Icon → Release build → **re-sign (Developer ID)** → DMG with `/Applications` link → optional notarize |
| `scripts/htools-release.entitlements` | Explicit entitlements for distribution re-signing: sandbox + user-selected-read-only, no `get-task-allow` |
| `scripts/generate_icon.py` | Synthetic app icon (PIL) → appiconset PNGs + `.icns` |
| `P0-验收清单.md` | Acceptance checklist: smoke path, memory targets, known limitations (**numbers in it can be stale**) |
| `2026-08-04_200338-htools-swift-toolkit.md` | Original implementation plan, architecture rationale, task order |
| `graphify-out/` | Knowledge graph (`graph.json`, `graph.html`, `GRAPH_REPORT.md`); untracked, not gitignored. `graphify query "<q>"` answers "where is X / what connects A and B" cheaply |

Directory ≠ category: `Tools/Converters/DateTimeConverterTool.swift` is registered under `.datetime`, and `Tools/Network/ChmodTool.swift` under `.development`.

## Development Commands

All from the repo root. Verified on this machine: Xcode 27.2 / Swift 6.4.2, `arm64-apple-macos27.2.0`.

```bash
# Logic tests — the only test suite (fast, no Xcode needed)
swift test --package-path HLogic
swift test --package-path HLogic --filter Base64Tests
swift test --package-path HLogic --filter 'HLogicTests.Base64Tests/testBase64RoundTrip'
swift test --package-path HLogic --list-tests

# App: Debug build (products land in build/Build/Products/Debug/)
xcodebuild -project htools.xcodeproj -scheme htools -configuration Debug \
           -derivedDataPath build build

# App: Release build (what packaging uses)
xcodebuild -project htools.xcodeproj -scheme htools -configuration Release \
           -derivedDataPath build build

# Run + measure memory (M7)
open build/Build/Products/Debug/htools.app
ps -o rss= -p "$(pgrep -x htools)" | awk '{printf "RSS: %.1f MB\n", $1/1024}'
xcrun footprint -p "$(pgrep -x htools)"

# Package: icon → Release build → re-sign → dist/htools-<version>.dmg
./scripts/package.sh                          # full pipeline (signs with Developer ID if present)
./scripts/package.sh --no-dmg                 # .app only
./scripts/package.sh --no-sign                # skip re-signing (internal only, not distributable)
./scripts/package.sh --universal              # arm64 + x86_64 (default: host arch only)
./scripts/package.sh --notarize <profile>     # sign + notarize + staple the dmg
./scripts/package.sh --icon-only              # regenerate icons only (rebuild needed to bake them in)
./scripts/package.sh --dry-run                # print the steps without executing

# Icon only
python3 scripts/generate_icon.py  # requires Pillow + iconutil
```

Notes:
- `-derivedDataPath build` is not optional in practice — `package.sh` and the docs assume products at `build/Build/Products/<Config>/`.
- `xcodebuild test -scheme htools` runs **nothing**: there is no app test target by design.
- There is no `Makefile`, no CI workflow, no linter/formatter config. Do not invent one.
- `--parallel` under `swift test` is not used here; keep the serial default.
- **`package.sh` re-signs the app on purpose.** Xcode builds with `Apple Development` and stamps `com.apple.security.get-task-allow`, which makes the bundle non-distributable. The script re-signs with `scripts/htools-release.entitlements` (sandbox, no `get-task-allow`) and verifies the result; it fails loudly if that entitlement survives.
- Icon generation is optional: with no Pillow installed the script reuses the committed PNGs instead of failing. Only when the appiconset has no PNGs does it abort.
- `--notarize <profile>` needs a keychain profile from `xcrun notarytool store-credentials`. Without it the dmg is signed but Gatekeeper still rejects it (`source=Unnotarized Developer ID`).

## Code Conventions & Common Patterns

### Formatting

- **Card surfaces come from `CardBackground()`** — never a bare `Color(nsColor: .textBackgroundColor)` fill; it is invisible in light mode.
- **4-space indent, no tabs.** K&R braces (opening brace on the same line). No trailing semicolons.
- **6-line file header**, identical in both targets:
  ```swift
  //
  //  Base64.swift
  //  htools            // or: HLogic
  //
  //  Created by fly hy on 8/4/26.
  //
  ```
- One file-scope `// MARK: - <中文模块名>` after the imports. Tool files additionally use `// MARK: - <中文工具名>`.
- **Comments and doc comments are Chinese.** Every public declaration gets a one-line `///` noun-phrase doc (`/// 计算 SHA256 摘要（小写 hex）`).

### `HLogic` API shape — the dominant pattern

**Top-level `public enum` as a namespace + `public static func`.** 22 of 23 types are `enum`; the only `struct` is `TextStatistics`. Zero classes, zero generics, zero `async`, zero `mutating`, zero `Result`, zero protocols.

```swift
public enum Base64 {
    /// 标准 Base64 编码（含 = 填充）
    public static func encode(_ string: String) -> String { … }

    /// 标准 Base64 解码；非法输入返回 nil
    public static func decode(_ string: String) -> String? { … }
}
```

Member order inside each enum: nested option/result types → nested error type → `private static let` tables → public funcs → private helpers.

Access control: **explicit `public` on everything externally visible, `private` on every helper.** No `internal`/`fileprivate`/`open` keywords exist in the codebase.

Naming: types `UpperCamelCase`; funcs `lowerCamelCase` with prose argument labels (`hmac(message:key:algorithm:output:)`, `calculate(part:whole:)`); `_` for the first parameter when the verb is the flow (`encode(_:)`).

### Error handling

- **Two deliberate contracts, never mixed inside one module:**
  - `throws` + a **nested `public enum …: LocalizedError`** inside the tool enum (`Base64`/`BaseNumber`/`URLCodec` are the exceptions and return `String?`).
  - `nil` for "invalid input is expected", documented as `非法输入返回 nil`.
- `errorDescription` is **always Chinese**. Cases are named `invalidX`/`emptyX`/`unknownX`; payloads carry detail (`.invalidJSON(String)`).
- Nested system errors are stringified, not re-wrapped: `FormatError.invalidJSON(error.localizedDescription)`.
- No `fatalError`, no `print`, no `assert` in `HLogic`.
- The UI never matches on error types — it renders `error.localizedDescription`:
  ```swift
  do {
      result = try HmacCalculator.hmac(message: message, key: key, algorithm: algorithm, output: output)
      errorMessage = nil
  } catch {
      result = ""
      errorMessage = error.localizedDescription
  }
  ```

### Async / debounce contract (M4)

Debounce is **200 ms**, implemented as a cancelled-and-replaced stored `Task`. Inputs over a size threshold go to `Task.detached(priority: .userInitiated)`; results return via `await MainActor.run`. Copy this verbatim rather than inventing a variant:

```swift
/// 防抖任务（取消式）：输入停止 200ms 后才计算
private var computeTask: Task<Void, Never>?

func scheduleCompute() {
    computeTask?.cancel()
    computeTask = Task {
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        compute()
    }
}

private func compute() {
    let text = input
    guard !text.isEmpty else { output = ""; errorMessage = nil; return }
    // 小文本主线程直算；大文本（>256KB）走后台，避免卡 UI（M4）
    if text.utf8.count > 256 * 1024 {
        let direction = direction          // snapshot before leaving the actor
        let mode = mode
        Task.detached(priority: .userInitiated) {
            let (result, error) = Self.compute(text, direction: direction, mode: mode)
            await MainActor.run {
                self.output = result
                self.errorMessage = error
            }
        }
    } else {
        (output, errorMessage) = Self.compute(text, direction: direction, mode: mode)
    }
}

/// 纯计算：返回（结果文本，错误信息）；nonisolated 以便后台任务调用
nonisolated private static func compute(...) -> (String, String?) { … }
```

Existing thresholds (deliberately not uniform — match the module you touch): Base64/URLCodec `256 * 1024`, HashCalculator `512 * 1024`, JSONFormatter/YamlConverter `128 * 1024`, TextDiff `estimatedCells > 2_000_000` (O(n×m) guard, not a byte count). 16 smaller tools call `compute()` directly with no debounce. No `onDisappear` cancellation exists anywhere.

### State management

- Global: `@Observable final class AppState` owned by `@State` in `htoolsApp`, injected with `.environment(appState)`, read with `@Environment(AppState.self)`.
- Bindings into it: shadow it inside `body` — `@Bindable var appState = appState` — then `$appState.selectedTool`.
- Per-tool state: plain `@State` fields (18 tools) **or**, when the tool needs an owned `Task` handle plus background writeback, a file-scope sibling class:
  ```swift
  /// Base64 工具状态：@Observable 引用类型，允许后台任务回写（M4）
  @MainActor @Observable final class Base64ToolModel { … }
  ```
  held as `@State private var model = Base64ToolModel()`. Model = `<Feature>ToolModel`; the view keeps the `Tool` suffix.
- Previews: `#Preview { ContentView().environment(AppState()) }`.

### Tool screen idiom

No tool draws its own header, and no tool sets `.navigationTitle` — `ToolHostView` owns icon, name, description, divider, and it is the only title on screen. Every screen is:

```swift
VStack(alignment: .leading, spacing: 12) {
    // controls: fixed-width, left-aligned, never maxWidth: .infinity
    HStack(spacing: 8) {
        Picker("方向", selection: $model.direction) { … }
            .pickerStyle(.segmented).labelsHidden().frame(width: 160)
        Spacer(minLength: 0)
    }
    InputTextEditor(text: $model.input, placeholder: "…").frame(height: 150)
        .onChange(of: model.input) { _, _ in model.scheduleCompute() }
    if let errorMessage = model.errorMessage {
        Text(errorMessage).font(.caption).foregroundStyle(.red)
    }
    OutputSection(text: model.output, label: "结果").frame(maxHeight: .infinity)
}
.onAppear { model.scheduleCompute() }
```

Read-only key/value results use `VStack(alignment: .leading, spacing: 4)` of `CopyableValueRow(label:value:)`. Picker enums are nested in the View: `enum Direction: String, CaseIterable` with **short** Chinese `rawValue` (`编码`/`解码`, not `编码（文本 → Base64）` — long labels overflow a segmented segment), iterated by `ForEach(Direction.allCases, id: \.self)`.

### Surface, sizing and shortcut rules (learned the hard way)

- **Never hand-roll a card.** `CardBackground()` (in `SharedComponents.swift`) is the only card surface: `textBackgroundColor` fill + `Color.primary.opacity(0.14)` border. `textBackgroundColor` alone is invisible in light mode — that was the original bug in 14 places.
- **`ScrollView` is greedy.** `.frame(maxHeight: N)` does not shrink it; a 5-row list would draw a full-window-high card. Give it a content-derived height: `.frame(height: min(CGFloat(count) * rowHeight + padding, cap))`.
- **Empty output must not look like output.** `OutputSection` renders its `emptyHint` in `.callout` + `.tertiary` and real results in monospaced selectable text. Keep that distinction.
- **One shortcut owner per screen.** `InputTextEditor(isPrimaryInput:)` owns ⌘⌫, `OutputSection(isPrimaryOutput:)` owns ⌘⇧C; pass `false` on the second instance (DateTime has two outputs, TextDiff two inputs).
- **⌘F needs an explicit hook.** `.searchable` does not register ⌘F; `SidebarView` pairs `.searchFocused($searchFieldFocused)` with a hidden `Button { searchFieldFocused = true }.keyboardShortcut("f", modifiers: .command)` in `.background`.
- **Pin button is hover-only** in `ToolRow` (`@State private var isHovering` + `.onHover`, `.opacity`/`.allowsHitTesting`/`.accessibilityHidden` driven by `isPinned || isHovering`). Do not make it always visible again — 22 constant glyphs drown the tool names.

Remaining duplicate you may meet and should not add more of: the 4-line error render (14 copies) and the debounce body (4 copies). Prefer the existing shared components.

### Adding a tool — the full recipe

1. `HLogic/Sources/HLogic/<Area>/<Name>.swift` — `public enum <Name>` + static funcs + nested `LocalizedError`. No pbxproj/`Package.swift` change (SPM globs `Sources/HLogic`).
2. `HLogic/Tests/HLogicTests/<Area>/<Name>Tests.swift` — `import XCTest` + `@testable import HLogic`, `final class <Name>Tests: XCTestCase`. Red first, then green (`swift test --filter <Name>Tests`).
3. `htools/Tools/<Group>/<Name>Tool.swift` — header, `import SwiftUI` + `import HLogic`, `// MARK: - <中文名>`, `struct <Name>Tool: View`, using the idiom above.
4. `htools/Core/ToolRegistry.swift` — **two edits**: add `let <name> = ToolDefinition(...)` and append it to the `all` array inside `toolsByCategory`. Ids are kebab-case (`base64`, `url-codec`, `ipv4-subnet`); `keywords` are bilingual; `icon` is an SF Symbol name; `factory: { AnyView(<Name>Tool()) }`.

```swift
let base64 = ToolDefinition(
    id: "base64",
    name: "Base64 编解码",
    icon: "arrow.left.arrow.right.circle",
    category: .converters,
    keywords: ["base64", "编码", "解码", "encode", "decode", "urlsafe"],
    description: "Base64 字符串编解码，支持标准与 URL 安全两种模式",
    factory: { AnyView(Base64Tool()) }
)
```

A tool missing from `all` is silently unreachable — nothing self-registers. Section order comes from `ToolCategory.allCases` (`converters`, `crypto`, `formatters`, `text`, `datetime`, `network`, `math`, `development`); within-section order comes from the `all` array; empty categories are filtered out.

## Important Files

| File | Why it matters |
|---|---|
| `htools/htoolsApp.swift` | `@main`, single `WindowGroup`, `.windowResizability(.contentMinSize)`, `AppState` injection |
| `htools/ContentView.swift` | `NavigationSplitView { SidebarView() } detail: { NavigationStack { if let tool … } }`; min frame 860×560 |
| `htools/Core/ToolDefinition.swift` | `ToolCategory` + `ToolDefinition` (`id/name/icon/category/keywords/description/factory`); `Hashable` is manual over `id` only because the factory closure is not comparable |
| `htools/Core/ToolRegistry.swift` | The only catalog. `toolsByCategory` static tuple array, `allTools`, `search(_:)` |
| `htools/UI/ToolHostView.swift` | The **single** `tool.factory()` call site — the M2 invariant |
| `htools/UI/Components/SharedComponents.swift` | `CardBackground`, `InputTextEditor(isPrimaryInput:)`, `OutputSection(isPrimaryOutput:)`, `CopyableValueRow`, `copyToPasteboard` — always use these instead of re-rolling |
| `htools/App/AppState.swift` | `@Observable`; pins persisted under `UserDefaults` key `pinnedToolIDs` |
| `htools.xcodeproj/project.pbxproj` | `objectVersion = 77`, `PBXFileSystemSynchronizedRootGroup` for `htools/`, local package reference to `HLogic` (hand-patched `A1B2C3D4…` GUIDs) |
| `HLogic/Package.swift` | `swift-tools-version: 6.0`, `.macOS(.v15)`, two targets, zero dependencies |
| `HLogic/Format/YamlConverter.swift` | 448-line hand-written YAML subset. Supported: block mapping/sequence, scalar inference, `#` comments, double-quoted strings. **Rejected, never silently mis-parsed:** anchors/aliases/tags, block scalars `|`/`>`, flow `{a: 1}`, multi-document `---` |
| `HLogic/Support/StringExtensions.swift` | `String.trimmed` / `.isBlank`. Unused *inside* `HLogic`; six app tool views rely on them |

## Runtime/Tooling Preferences

- **Platform:** macOS only. App deployment target `MACOSX_DEPLOYMENT_TARGET = 26.5`; bundle id `com.hyfly.htools`; `MARKETING_VERSION = 1.0`. The package declares `.macOS(.v15)` — a floor, not a ceiling; harmless, but `HLogic` code cannot use 26.x-only APIs without bumping that manifest.
- **Language modes differ by unit, by design:** app target `SWIFT_VERSION = 5.0` plus `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and `SWIFT_APPROACHABLE_CONCURRENCY = YES`; the package gets Swift 6 mode from `swift-tools-version: 6.0`. Expect extra strictness inside `HLogic` (static `let`s must be `Sendable`).
- **Package manager:** SwiftPM, local path reference only (`XCLocalSwiftPackageReference`). No `Package.resolved`, nothing to resolve.
- **No Node/Bun, no pip/npm workflows.** The only scripting runtime is `python3` for `scripts/generate_icon.py`, which needs **Pillow** (`from PIL import …`) and uses macOS `iconutil`.
- **Schemes are auto-created**, not checked in — no `*.xcscheme` in git. `-scheme htools` works because Xcode synthesizes it; do not assume a shared scheme file exists.
- **Sandbox:** `ENABLE_APP_SANDBOX = YES`, `ENABLE_USER_SELECTED_FILES = readonly`, hardened runtime on, `CODE_SIGN_STYLE = Automatic` (team `8MFNJGDG8Z`). Build-time entitlements are synthesized from build settings; **`scripts/htools-release.entitlements` is the explicit copy used by `package.sh` for re-signing** (same sandbox + user-selected-read-only, deliberately without `get-task-allow`). Keep the two in sync when a capability changes.
  - **No network entitlement** — `URLSession` will fail at runtime. Don't add networking without adding `com.apple.security.network.client` (and prefer a real `.entitlements` file over the toggle soup).
  - Zero file I/O today; no `NSOpenPanel`/`fileImporter` anywhere. Clipboard and container-scoped `UserDefaults` do work.
  - A raw `xcodebuild -configuration Release` product carries `com.apple.security.get-task-allow = true` (Apple Development signing) and cannot be distributed. `package.sh` re-signs with Developer ID and drops it; run `codesign -d --entitlements :- <app>` to confirm. Without `--notarize` the dmg is signed but Gatekeeper still reports `Unnotarized Developer ID`.
- **`graphify-out/`** is untracked and **not** in `.gitignore`.

## Testing & QA

- **Framework:** XCTest only (no swift-testing, no `@Test`/`#expect`). Plain `import XCTest` + `@testable import HLogic`. `@testable` is real, not decorative: making a symbol `private` is a **test compile break**.
- **Shape:** `final class <Module>Tests: XCTestCase`, one class per source file, mirroring `Sources/HLogic/<Area>/`. 23 files, **126 test methods**. 125 of 126 are declared `throws`; there is no `setUp`/`tearDown`, no fixtures directory, no shared helper (the only helper is a private `makeJWT` inside `JwtDecoderTests`).
- **Naming encodes the contract:** `test<Subject><Expectation>` — and the suffix tells you the failure style: `…Throws` = `XCTAssertThrowsError` (32 uses), `…ReturnsNil` = `XCTAssertNil` (9 uses).
- **What is asserted:** RFC known vectors (SHA-256(`"abc"`), MD5 RFC 1321, HMAC-SHA256/512), round-trips (Base64, chmod 644/600/755/777, JSON↔YAML), boundary values (empty, `0`, negative, `/32`, `/33`, `000`, `777`), and **CJK/emoji as first-class cases** (Base64 of `"Hello, 工具箱!"`, HTML numeric entity → 😀, UTF-16 `NSRange` alignment regressions). Use `accuracy:` for every `Double` comparison.
- **Coverage status:** every one of the 22 logic modules has a dedicated test file — there is **no untested-module gap**. Gaps are at API granularity: `StringExtensions` (only `SmokeTests`), `DateTimeConverter.now()` and the `"本地"` timezone branch, `HttpStatus.category(for:)`, `PasswordGenerator.charset(for:)`, `TextDiff.diff(oldLines:newLines:)` and its `maxCells` fallback, `DecodedJWT.issuedAtTimestamp`, `RegexTester`'s `multiline:`, and several error cases (`HmacError.emptyKey`, `GenerateError.emptyCharset`, `GenerateError.filterFailed`).
- **Expectations:** goldens are literal strings for hashes/encodings; ranges only for random output (`LoremIpsum`, `UUIDGenerator`). No code-coverage threshold is configured (`--enable-code-coverage` is off by default); the practical bar is "each tool ships with a red→green test file".

### Test gotchas

- **Nondeterminism:** `LoremIpsum` uses `Int.random`; `UUIDGenerator` varies (`generateV4()` is lowercase, `generateV4(count:)` is **uppercase** — inconsistent, don't "fix" one side silently); passwords come from CryptoKit randomness. Never assert exact output for these.
- `UUIDGeneratorTests.testUppercase` is tautological (`x == x.uppercased()`), a false green — replace it with a real case assertion rather than trusting it.
- `YamlConverterTests.testRoundTrip` compares `NSDictionary.description` strings; ordering is unspecified — prefer a deep equality if you touch it.
- `JSONFormatterTests.testFormat` pins Apple's `"key" : value` spacing and `.sortedKeys` ordering. Don't "fix" the spacing without a decision.
- `DateTimeConverterTests` depends on tzdata (`Asia/Shanghai`) but formatters are `en_US_POSIX`, so system locale doesn't leak. No env setup required.
- Two method names repeat across classes (`testEmpty`, `testRoundTrip`) — use `--filter 'HLogicTests.<Class>/<method>'` for a single test.
- `TextStatistics` reports empty text as **1 line**, and `TextDiff` must special-case empty `split` (an empty string splits to `[""]`, not `[]`). Preserve both if you rewrite either module.

### Before you call a change done

```bash
swift test --package-path HLogic                      # 126/126 must pass
xcodebuild -project htools.xcodeproj -scheme htools -configuration Debug -derivedDataPath build build
```

Then smoke the affected tool in the running app, and re-check memory if you touched view lifetime, state retention, or a compute path.

For UI work, check **both appearances**: the card border, the segmented pickers and the empty states are the parts that break in light mode while looking fine in dark. `defaults read -g AppleInterfaceStyle` tells you which one you are looking at; switch with `osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'` and always restore the user's setting afterwards.
