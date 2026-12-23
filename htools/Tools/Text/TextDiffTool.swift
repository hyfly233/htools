//
//  TextDiffTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - 文本差异对比工具

/// 行级文本 diff：原文/新文左右并排，删除行红底、新增行绿底
struct TextDiffTool: View {
    /// 对比结果展示模式
    enum DisplayMode: String, CaseIterable {
        case sideBySide = "并排"
        case unified = "统一"
    }

    @State private var model = TextDiffToolModel()
    @State private var showHistory = false
    @State private var historyEditor: HistoryEditor?
    @State private var pendingHistoryEditor: HistoryEditor?


    var body: some View {
        @Bindable var model = model

        // GeometryReader 显式撑满：工具根视图若不显式占用父容器尺寸，
        // 在 NavigationStack 中只按内容固有尺寸渲染，窗口放大时不会跟着拉伸（布局坑）
        GeometryReader { outer in
            VStack(alignment: .leading, spacing: 12) {
                // 输入区：左右两个输入框（均分宽度）
                HStack(alignment: .top, spacing: 12) {
                    TextInputPanel(title: "原文", text: $model.oldText, isPrimaryInput: true)
                        .frame(maxWidth: .infinity)
                    TextInputPanel(title: "新文", text: $model.newText, isPrimaryInput: false)
                        .frame(maxWidth: .infinity)
                }
                .frame(height: 140)
                .onChange(of: model.oldText) { _, newValue in model.oldTextEdited(newValue) }
                .onChange(of: model.newText) { _, newValue in model.newTextEdited(newValue) }
                // 展示模式 + 统计条 + 历史记录操作
                HStack(spacing: 12) {
                    Picker("显示模式", selection: $model.displayMode) {
                        ForEach(DisplayMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 128)
                    .onChange(of: model.displayMode) { _, _ in model.displayModeDidChange() }

                    Text("\(model.operations.count) 行")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("+\(model.insertCount) 新增")
                        .font(.caption.monospaced())
                        .foregroundStyle(.green)
                    Text("−\(model.deleteCount) 删除")
                        .font(.caption.monospaced())
                        .foregroundStyle(.red)
                    Spacer(minLength: 0)
                    Button {
                        historyEditor = HistoryEditor(
                            entryID: nil,
                            name: model.suggestedHistoryName()
                        )
                    } label: {
                        Label("保存历史", systemImage: "bookmark")
                    }
                    .controlSize(.small)
                    .disabled(model.oldText.isBlank && model.newText.isBlank)
                    .help("将当前对比保存到历史记录（可命名）")

                    Button {
                        showHistory.toggle()
                    } label: {
                        Label("历史记录（\(model.history.count)）", systemImage: "clock.arrow.circlepath")
                    }
                    .controlSize(.small)
                    .help("查看历史记录")
                    .popover(isPresented: $showHistory, arrowEdge: .bottom) {
                        TextDiffHistoryPanel(
                            entries: model.history,
                            onRestore: { entry in
                                model.restore(entry)
                                showHistory = false
                            },
                            onRename: { entry in
                                pendingHistoryEditor = HistoryEditor(entryID: entry.id, name: entry.displayName)
                                showHistory = false
                            },
                            onDelete: { entry in model.deleteHistory(entry) },
                            onClear: { model.clearHistory() },
                            onDismissed: {
                                // 弹层完全收起后再打开命名表单，避免嵌套展示冲突
                                if let pending = pendingHistoryEditor {
                                    pendingHistoryEditor = nil
                                    historyEditor = pending
                                }
                            }
                        )
                        .frame(width: 380, height: 400)
                    }
                }

                if let blocked = model.storageMessage {
                    Text(blocked)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                // diff 展示区：高度取"内容需要的高度"与"容器剩余高度"的较小值。
                // 固定用剩余高度会让 4 行 diff 配一整个屏幕高的空卡片。
                let available = max(200, outer.size.height - 200)
                let contentHeight = CGFloat(model.operations.count) * 18 + 8
                DiffView(operations: model.operations, mode: model.displayMode)
                    .frame(width: outer.size.width, height: min(available, max(160, contentHeight)))
            }
            .frame(width: outer.size.width, height: outer.size.height, alignment: .topLeading)
            .onAppear { model.onAppear() }
            .onDisappear { model.onDisappear() }
            .disabled(!model.isLoaded)
            .overlay {
                if !model.isLoaded {
                    ProgressView("正在加载…")
                        .padding(16)
                        .background(CardBackground())
                }
            }
        }
        .sheet(item: $historyEditor) { editor in
            HistoryNameEditor(
                title: editor.entryID == nil ? "保存历史记录" : "重命名历史记录",
                initialName: editor.name,
                canSave: editor.entryID != nil || !(model.oldText.isBlank && model.newText.isBlank),
                onCancel: { historyEditor = nil },
                onSave: { name in
                    if let entryID = editor.entryID {
                        model.renameHistory(id: entryID, name: name)
                    } else {
                        model.saveSnapshot(name: name)
                    }
                    historyEditor = nil
                }
            )
        }
    }
}

// MARK: - 历史记录命名

/// 历史记录命名表单的绑定模型：entryID 为 nil 表示新建
private struct HistoryEditor: Identifiable {
    let id = UUID()
    let entryID: UUID?
    let name: String
}

/// 保存/重命名历史记录的小表单
private struct HistoryNameEditor: View {
    let title: String
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: (String) -> Void
    @State private var name: String

    init(
        title: String,
        initialName: String,
        canSave: Bool,
        onCancel: @escaping () -> Void,
        onSave: @escaping (String) -> Void
    ) {
        self.title = title
        self.canSave = canSave
        self.onCancel = onCancel
        self.onSave = onSave
        _name = State(initialValue: initialName)
    }

    /// 去除首尾空白后的名称
    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 名称为空或当前对比为空时不可保存
    private var canCommit: Bool {
        canSave && !trimmedName.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            TextField("名称", text: $name, prompt: Text("输入历史记录名称…"))
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    if canCommit { onSave(trimmedName) }
                }
            HStack {
                Spacer()
                Button("取消") { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") { onSave(trimmedName) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCommit)
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}

// MARK: - 工具状态与持久化

/// 文本对比草稿（用于切换工具/重启后恢复输入）
nonisolated struct TextDiffDraft: Codable, Sendable {
    var oldText: String
    var newText: String
    /// 旧草稿没有该字段，缺失时使用默认并排模式
    var displayMode: String?
}

/// 线程安全的 UserDefaults 访问包装：迁移成功后在后台立即清除旧版敏感键
nonisolated final class DefaultsBox: @unchecked Sendable {
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
    }

    func remove(_ key: String) {
        defaults.removeObject(forKey: key)
    }
}

/// 文本对比工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class TextDiffToolModel {
    var oldText: String
    var newText: String
    var displayMode: TextDiffTool.DisplayMode
    private(set) var operations: [TextDiff.Operation] = []
    private(set) var insertCount = 0
    private(set) var deleteCount = 0
    private(set) var history: [TextDiffHistoryEntry] = []

    /// 防抖任务（取消式）：输入停止 200ms 后才计算
    private var computeTask: Task<Void, Never>?
    /// 大文本 diff 后台任务句柄
    private var workerTask: Task<Void, Never>?
    /// 计算代次：后台结果回来时只接受最新一次，避免旧结果覆盖新输入
    private var computeGeneration = 0
    /// 清空/删除当前记录后抑制离开时的自动快照，直到输入再次变化或手动保存（跨视图持久化）
    private var suppressAutoSnapshot = false
    /// 草稿是否有未保存修改（包含写入进行中与失败待重试）
    private var draftDirty = false
    /// 草稿内容版本：每次输入/模式变化递增，用于写入完成时判断是否仍有更新内容
    private var draftChangeVersion = 0
    private var nextDraftWriteID = 0
    private var latestDraftWriteID = 0
    private var draftWriteError: String?
    /// 历史记录是否有未保存修改
    private var historyDirty = false
    private var historyRevision = 0
    private var nextHistoryWriteID = 0
    private var latestHistoryWriteID = 0
    private var historyWriteError: String?
    /// 持久化状态是否已异步加载完成
    private var didApplyLoad = false
    private var loadTask: Task<Void, Never>?
    /// 视图用：加载完成前禁用编辑/历史操作，避免异步加载竞态
    var isLoaded: Bool { didApplyLoad }
    /// 备份/读取失败时禁止覆盖对应文件，避免丢失可恢复数据
    private var draftWriteBlocked = false
    private var historyWriteBlocked = false
    private(set) var storageBlockedMessage: String?
    /// 展示给用户的持久化错误提示（阻塞提示优先，其次为写失败信息）
    var storageMessage: String? {
        storageBlockedMessage ?? draftWriteError ?? historyWriteError
    }
    /// 加载/程序化写入后，忽略由 SwiftUI onChange 回传的同值事件
    private var programmaticOldText: String?
    private var programmaticNewText: String?
    private let defaults: UserDefaults

    /// 旧版 UserDefaults 键（首次读取时迁移到 Application Support 文件）
    nonisolated private static let draftKey = "textDiffDraft"
    nonisolated private static let historyKey = "textDiffHistory"
    private static let suppressKey = "textDiffSuppressAutoSnapshot"
    /// 文件存储名（放 Application Support，避免多 MB 文本塞进 UserDefaults）
    nonisolated private static let draftFileName = "textdiff-draft.json"
    nonisolated private static let historyFileName = "textdiff-history.json"
    /// 串行 I/O 队列：草稿/历史/加载修复写入全部串行化；切换/退出时同步 flush
    nonisolated private static let ioQueue = DispatchQueue(label: "htools.textdiff.io", qos: .utility)

    /// 首次打开时的示例文本
    private static let sampleOld = """
    第一行
    第二行
    第三行
    """
    private static let sampleNew = """
    第一行
    第二行（修改）
    第三行
    第四行（新增）
    """

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        suppressAutoSnapshot = defaults.bool(forKey: Self.suppressKey)
        oldText = Self.sampleOld
        newText = Self.sampleNew
        displayMode = .sideBySide
    }

    /// 更新并持久化自动快照抑制状态
    private func setSuppressAutoSnapshot(_ value: Bool) {
        suppressAutoSnapshot = value
        defaults.set(value, forKey: Self.suppressKey)
    }

    // MARK: 生命周期

    /// 进入工具：异步加载持久化状态，加载完成后计算；未完成加载时重试
    func onAppear() {
        if !didApplyLoad {
            startAsyncLoad()
        } else {
            if historyDirty { persistHistory() }
            computeNow()
        }
    }

    /// 离开工具：同步等待草稿/历史写入并记录当前对比，失败保留脏位与错误供下次重试
    func onDisappear() {
        computeGeneration += 1
        computeTask?.cancel()
        workerTask?.cancel()
        loadTask?.cancel()
        // 尚未加载完成：不写入任何数据，也不覆盖磁盘上的原始文件
        guard didApplyLoad else { return }
        if draftDirty {
            saveDraft(wait: true)
        }
        if !suppressAutoSnapshot {
            recordSnapshot(name: "")
        }
        if historyDirty {
            persistHistory(wait: true)
        }
        Self.flushStorage()
    }

    /// 后台读取/解码磁盘数据，避免首次进入在 MainActor 同步阻塞；文件操作走 ioQueue
    private func startAsyncLoad() {
        loadTask?.cancel()
        let legacyDraft = defaults.data(forKey: Self.draftKey)
        let legacyHistory = defaults.data(forKey: Self.historyKey)
        let defaultsBox = DefaultsBox(defaults)
        loadTask = Task.detached(priority: .userInitiated) {
            guard let loaded = Self.loadState(
                legacyDraft: legacyDraft,
                legacyHistory: legacyHistory,
                defaultsBox: defaultsBox,
                shouldCancel: { Task.isCancelled }
            ) else { return }
            await MainActor.run {
                guard !Task.isCancelled, !self.didApplyLoad else { return }
                self.applyLoadedState(loaded)
            }
        }
    }

    private func applyLoadedState(_ loaded: LoadedState) {
        history = loaded.history
        draftWriteBlocked = loaded.draftWriteBlocked
        historyWriteBlocked = loaded.historyWriteBlocked
        draftDirty = false
        historyDirty = false
        draftWriteError = nil
        historyWriteError = nil
        if loaded.loadFailed {
            storageBlockedMessage = "草稿/历史读取失败，已停止写回以避免覆盖现有数据，请检查磁盘权限与空间"
        } else if draftWriteBlocked || historyWriteBlocked {
            storageBlockedMessage = "损坏文件备份失败，已停止写回草稿/历史以避免覆盖数据，请检查磁盘权限与空间"
        }
        if let old = loaded.oldText, let new = loaded.newText {
            if oldText != old {
                programmaticOldText = old
                oldText = old
            }
            if newText != new {
                programmaticNewText = new
                newText = new
            }
        }
        if let modeRaw = loaded.displayModeRaw,
           let mode = TextDiffTool.DisplayMode(rawValue: modeRaw) {
            displayMode = mode
        }
        didApplyLoad = true
        computeNow()
    }

    // MARK: 计算

    /// 原文输入变化（忽略加载时程序化赋值回传的 onChange）
    func oldTextEdited(_ value: String) {
        if let expected = programmaticOldText, value == expected {
            programmaticOldText = nil
            return
        }
        programmaticOldText = nil
        inputDidChange()
    }

    /// 新文输入变化（忽略加载时程序化赋值回传的 onChange）
    func newTextEdited(_ value: String) {
        if let expected = programmaticNewText, value == expected {
            programmaticNewText = nil
            return
        }
        programmaticNewText = nil
        inputDidChange()
    }

    /// 用户编辑输入：标记草稿脏位并安排防抖计算
    func inputDidChange() {
        guard didApplyLoad else { return }
        draftChangeVersion &+= 1
        draftDirty = true
        if suppressAutoSnapshot { setSuppressAutoSnapshot(false) }
        scheduleCompute()
    }

    /// 200ms 防抖 + 大输入后台计算（M4）
    func scheduleCompute() {
        computeGeneration += 1
        computeTask?.cancel()
        workerTask?.cancel()
        computeTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            computeNow()
        }
    }

    /// 当前文本行数（与 TextDiff 的 newline 语义对齐；空文本按 0 行计）
    private static func lineCount(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        return text.reduce(1) { $1.isNewline ? $0 + 1 : $0 }
    }

    private func applyOperations(_ ops: [TextDiff.Operation]) {
        operations = ops
        insertCount = ops.filter { $0.kind == .insert }.count
        deleteCount = ops.filter { $0.kind == .delete }.count
    }

    private func computeNow() {
        let old = oldText
        let new = newText
        if draftDirty {
            saveDraft(wait: false)
        }
        computeGeneration += 1
        let generation = computeGeneration

        // 两侧都为空时无需 diff
        guard !old.isEmpty || !new.isEmpty else {
            applyOperations([])
            return
        }

        // 先按字节量判断，超阈值直接后台；否则再按行数估算
        let totalBytes = old.utf8.count + new.utf8.count
        let shouldOffload: Bool
        if totalBytes > 512 * 1024 {
            shouldOffload = true
        } else {
            let oldLines = Self.lineCount(old)
            let newLines = Self.lineCount(new)
            let estimatedCells = max(1, oldLines) * max(1, newLines)
            let totalLines = oldLines + newLines
            shouldOffload = estimatedCells > 2_000_000 || totalLines > 50_000
        }
        if shouldOffload {
            let previousWorker = workerTask
            workerTask = Task.detached(priority: .userInitiated) {
                if let previousWorker, !previousWorker.isCancelled {
                    await previousWorker.value
                }
                guard !Task.isCancelled else { return }
                let ops = TextDiff.diff(old: old, new: new, shouldCancel: { Task.isCancelled })
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard !Task.isCancelled, self.computeGeneration == generation else { return }
                    self.applyOperations(ops)
                }
            }
        } else {
            guard computeGeneration == generation else { return }
            applyOperations(TextDiff.diff(old: old, new: new))
        }
    }

    /// 展示模式切换后保存到草稿
    func displayModeDidChange() {
        guard didApplyLoad else { return }
        draftChangeVersion &+= 1
        draftDirty = true
        saveDraft(wait: false)
    }

    // MARK: 历史记录

    /// 新建历史记录时建议的默认名称
    func suggestedHistoryName() -> String {
        "对比记录 \(history.count + 1)"
    }

    /// 应用历史变更并更新版本/脏位
    private func applyHistory(_ updated: [TextDiffHistoryEntry], persist: Bool) {
        history = updated
        historyRevision &+= 1
        historyDirty = true
        if persist { persistHistory() }
    }

    /// 把当前对比记入历史但不写盘；返回是否有变化
    @discardableResult
    private func recordSnapshot(name: String) -> Bool {
        if suppressAutoSnapshot { setSuppressAutoSnapshot(false) }
        let updated = TextDiffHistory.recorded(oldText: oldText, newText: newText, name: name, into: history)
        guard updated != history else { return false }
        applyHistory(updated, persist: false)
        return true
    }

    /// 把当前对比保存到历史记录（相同内容去重，最多保留 50 条；无变化则不重写文件）
    func saveSnapshot(name: String = "") {
        guard didApplyLoad else { return }
        if recordSnapshot(name: name) {
            persistHistory()
        }
    }

    /// 重命名历史记录
    func renameHistory(id: UUID, name: String) {
        guard didApplyLoad else { return }
        let updated = TextDiffHistory.renamed(id: id, name: name, in: history)
        guard updated != history else { return }
        applyHistory(updated, persist: true)
    }

    /// 载入历史记录到输入框（保留原文/新文）
    func restore(_ entry: TextDiffHistoryEntry) {
        guard didApplyLoad else { return }
        oldText = entry.oldText
        newText = entry.newText
        draftChangeVersion &+= 1
        draftDirty = true
        if suppressAutoSnapshot { setSuppressAutoSnapshot(false) }
        scheduleCompute()
    }

    /// 删除单条历史记录；若删的是当前内容对应记录，抑制离开时自动写回
    func deleteHistory(_ entry: TextDiffHistoryEntry) {
        guard didApplyLoad else { return }
        if entry.oldText == oldText && entry.newText == newText {
            setSuppressAutoSnapshot(true)
        }
        let updated = TextDiffHistory.removing(id: entry.id, from: history)
        guard updated != history else { return }
        applyHistory(updated, persist: true)
    }

    /// 清空全部历史记录；离开工具时不再立刻把当前内容写回
    func clearHistory() {
        guard didApplyLoad, !history.isEmpty else { return }
        setSuppressAutoSnapshot(true)
        applyHistory([], persist: true)
    }

    // MARK: 持久化

    /// Application Support/htools 目录（不存在时创建）
    nonisolated private static func storageDirectory() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = base.appendingPathComponent("htools", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            NSLog("htools: 创建存储目录失败: %@", error.localizedDescription)
            return nil
        }
        return directory
    }

    /// 异步加载后的状态快照
    nonisolated struct LoadedState: Sendable {
        let oldText: String?
        let newText: String?
        let displayModeRaw: String?
        let history: [TextDiffHistoryEntry]
        let draftWriteBlocked: Bool
        let historyWriteBlocked: Bool
        let loadFailed: Bool
    }

    /// 文件读取结果：区分「文件不存在」与真实读取失败
    nonisolated struct BlobReadResult: Sendable {
        let data: Data?
        let readFailed: Bool
    }

    /// 文件写入结果：携带可展示的错误原因
    nonisolated struct WriteOutcome: Sendable {
        let ok: Bool
        let error: String?
    }

    /// 读取单个存储文件（在 ioQueue 上串行执行）；文件已存在时清理旧键，不存在时迁移旧 UserDefaults 数据
    nonisolated private static func readBlob(
        fileName: String,
        legacyKey: String,
        legacy: Data?,
        defaultsBox: DefaultsBox
    ) -> BlobReadResult {
        ioQueue.sync {
            guard let directory = storageDirectory() else {
                return BlobReadResult(data: legacy, readFailed: true)
            }
            let fileURL = directory.appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                // 文件已是权威数据源：顺便清掉可能残留的旧版敏感内容
                defaultsBox.remove(legacyKey)
                do {
                    return BlobReadResult(data: try Data(contentsOf: fileURL), readFailed: false)
                } catch {
                    NSLog("htools: 读取 %@ 失败: %@", fileName, error.localizedDescription)
                    return BlobReadResult(data: nil, readFailed: true)
                }
            }
            guard let legacy else {
                return BlobReadResult(data: nil, readFailed: false)
            }
            do {
                try legacy.write(to: fileURL, options: .atomic)
                // 迁移成功后立即清除旧键，避免取消/退出导致敏感文本长期残留在 UserDefaults
                defaultsBox.remove(legacyKey)
                return BlobReadResult(data: legacy, readFailed: false)
            } catch {
                NSLog("htools: 迁移 %@ 失败: %@", fileName, error.localizedDescription)
                return BlobReadResult(data: legacy, readFailed: false)
            }
        }
    }

    /// 在后台线程读取/解码草稿与历史；所有文件写入/备份都在 ioQueue 上串行执行
    nonisolated private static func loadState(
        legacyDraft: Data?,
        legacyHistory: Data?,
        defaultsBox: DefaultsBox,
        shouldCancel: () -> Bool
    ) -> LoadedState? {
        if shouldCancel() { return nil }
        var oldText: String?
        var newText: String?
        var displayModeRaw: String?
        var draftBlocked = false
        var loadFailed = false
        let draftResult = readBlob(
            fileName: draftFileName,
            legacyKey: draftKey,
            legacy: legacyDraft,
            defaultsBox: defaultsBox
        )
        if shouldCancel() { return nil }
        if draftResult.readFailed {
            draftBlocked = true
            loadFailed = true
            NSLog("htools: 草稿读取失败，已禁止后续覆盖写回")
        }
        if let data = draftResult.data {
            if let draft = try? JSONDecoder().decode(TextDiffDraft.self, from: data) {
                oldText = draft.oldText
                newText = draft.newText
                displayModeRaw = draft.displayMode
            } else {
                let backedUp = ioQueue.sync { backupCorruptBlob(fileName: draftFileName) }
                if !backedUp {
                    draftBlocked = true
                    NSLog("htools: 草稿损坏且备份失败，已禁止后续覆盖写回")
                }
            }
        }

        if shouldCancel() { return nil }
        var history: [TextDiffHistoryEntry] = []
        var historyBlocked = false
        let historyResult = readBlob(
            fileName: historyFileName,
            legacyKey: historyKey,
            legacy: legacyHistory,
            defaultsBox: defaultsBox
        )
        if shouldCancel() { return nil }
        if historyResult.readFailed {
            historyBlocked = true
            loadFailed = true
            NSLog("htools: 历史读取失败，已禁止后续覆盖写回")
        }
        if let data = historyResult.data {
            let rawArray = (try? JSONSerialization.jsonObject(with: data)) as? [Any]
            let decodedResult = TextDiffHistory.decodeResult(data)
            history = decodedResult.entries
            let needsRepair = rawArray == nil || decodedResult.hadCorruptEntries
            if needsRepair {
                if shouldCancel() { return nil }
                var repairFailed = false
                ioQueue.sync {
                    guard let directory = storageDirectory() else {
                        repairFailed = true
                        return
                    }
                    let fileURL = directory.appendingPathComponent(historyFileName)
                    let hasOriginal = FileManager.default.fileExists(atPath: fileURL.path)
                    if hasOriginal {
                        let backup = backupURL(fileName: historyFileName, directory: directory)
                        do {
                            // 先复制备份，保持活动文件始终存在
                            try FileManager.default.copyItem(at: fileURL, to: backup)
                        } catch {
                            NSLog("htools: 备份损坏历史记录失败: %@", error.localizedDescription)
                            repairFailed = true
                            return
                        }
                    }
                    guard let validData = TextDiffHistory.encode(decodedResult.entries) else {
                        repairFailed = true
                        return
                    }
                    // 原子写入替换活动文件；失败时原文件保持不变（备份仍保留）
                    let outcome = writeBlobDirect(validData, fileName: historyFileName)
                    if !outcome.ok {
                        repairFailed = true
                    }
                }
                if repairFailed {
                    historyBlocked = true
                    NSLog("htools: 历史损坏且修复/备份失败，已禁止后续覆盖写回")
                }
            }
        }
        return LoadedState(
            oldText: oldText,
            newText: newText,
            displayModeRaw: displayModeRaw,
            history: history,
            draftWriteBlocked: draftBlocked,
            historyWriteBlocked: historyBlocked,
            loadFailed: loadFailed
        )
    }

    /// 直接在后台线程原子写入文件；返回结果与可展示的错误
    nonisolated private static func writeBlobDirect(_ data: Data, fileName: String) -> WriteOutcome {
        guard let directory = storageDirectory() else {
            NSLog("htools: 无法保存 %@（存储目录不可用）", fileName)
            return WriteOutcome(ok: false, error: "存储目录不可用")
        }
        let fileURL = directory.appendingPathComponent(fileName)
        do {
            try data.write(to: fileURL, options: .atomic)
            return WriteOutcome(ok: true, error: nil)
        } catch {
            NSLog("htools: 写入 %@ 失败: %@", fileName, error.localizedDescription)
            return WriteOutcome(ok: false, error: error.localizedDescription)
        }
    }

    /// 编码并写入草稿
    nonisolated private static func writeDraftWork(_ draft: TextDiffDraft, fileName: String) -> WriteOutcome {
        guard let data = try? JSONEncoder().encode(draft) else {
            NSLog("htools: 草稿 JSON 编码失败")
            return WriteOutcome(ok: false, error: "草稿 JSON 编码失败")
        }
        return writeBlobDirect(data, fileName: fileName)
    }

    /// 编码并写入历史记录
    nonisolated private static func writeHistoryWork(_ snapshot: [TextDiffHistoryEntry], fileName: String) -> WriteOutcome {
        guard let data = TextDiffHistory.encode(snapshot) else {
            NSLog("htools: 历史记录 JSON 编码失败")
            return WriteOutcome(ok: false, error: "历史记录 JSON 编码失败")
        }
        return writeBlobDirect(data, fileName: fileName)
    }

    /// 等待队列中所有挂起的文件写入完成
    private static func flushStorage() {
        ioQueue.sync {}
    }

    nonisolated private static func backupURL(fileName: String, directory: URL) -> URL {
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let suffix = UUID().uuidString.prefix(8)
        return directory.appendingPathComponent("\(fileName).corrupt-\(stamp)-\(suffix)")
    }

    /// 把损坏文件移到带时间戳的唯一备份；源文件不存在视为无需备份；返回是否可继续
    @discardableResult
    nonisolated private static func backupCorruptBlob(fileName: String) -> Bool {
        guard let directory = storageDirectory() else { return false }
        let fileURL = directory.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return true }
        let backupURL = backupURL(fileName: fileName, directory: directory)
        do {
            try FileManager.default.moveItem(at: fileURL, to: backupURL)
            return true
        } catch {
            NSLog("htools: 备份损坏文件 %@ 失败: %@", fileName, error.localizedDescription)
            return false
        }
    }

    /// 草稿写入完成回调：只有最新一次写入决定脏位与错误状态
    private func completeDraftWrite(writeID: Int, version: Int, outcome: WriteOutcome) {
        guard writeID == latestDraftWriteID else { return }
        if outcome.ok {
            if version == draftChangeVersion {
                draftDirty = false
            }
            draftWriteError = nil
        } else {
            draftDirty = true
            draftWriteError = "草稿保存失败：\(outcome.error ?? "未知错误")（将在下次变更或重新进入时重试）"
            NSLog("htools: %@", draftWriteError ?? "")
        }
    }

    /// 历史写入完成回调：只有最新一次写入决定脏位与错误状态
    private func completeHistoryWrite(writeID: Int, version: Int, outcome: WriteOutcome) {
        guard writeID == latestHistoryWriteID else { return }
        if outcome.ok {
            if version == historyRevision {
                historyDirty = false
            }
            historyWriteError = nil
        } else {
            historyDirty = true
            historyWriteError = "历史记录保存失败：\(outcome.error ?? "未知错误")（将在下次变更或重新进入时重试）"
            NSLog("htools: %@", historyWriteError ?? "")
        }
    }

    /// 保存当前输入草稿与展示模式；JSON 编码与写盘都放到串行 I/O 队列
    private func saveDraft(wait: Bool) {
        guard !draftWriteBlocked else {
            draftDirty = true
            draftWriteError = "草稿无法写入：损坏文件备份失败，已停止覆盖以避免丢失数据"
            NSLog("htools: 草稿写入已因备份失败被阻止")
            return
        }
        let draft = TextDiffDraft(oldText: oldText, newText: newText, displayMode: displayMode.rawValue)
        let version = draftChangeVersion
        nextDraftWriteID &+= 1
        let writeID = nextDraftWriteID
        latestDraftWriteID = writeID
        let fileName = Self.draftFileName
        if wait {
            let outcome = Self.ioQueue.sync { Self.writeDraftWork(draft, fileName: fileName) }
            completeDraftWrite(writeID: writeID, version: version, outcome: outcome)
        } else {
            Self.ioQueue.async { [weak self] in
                let outcome = Self.writeDraftWork(draft, fileName: fileName)
                Task { @MainActor [weak self] in
                    self?.completeDraftWrite(writeID: writeID, version: version, outcome: outcome)
                }
            }
        }
    }

    /// 保存历史记录；JSON 编码与写盘都在串行 I/O 队列执行，wait=true 供离场/退出同步等待结果
    private func persistHistory(wait: Bool = false) {
        guard !historyWriteBlocked else {
            historyDirty = true
            historyWriteError = "历史记录无法写入：损坏文件备份失败，已停止覆盖以避免丢失数据"
            NSLog("htools: 历史记录写入已因备份失败被阻止")
            return
        }
        let snapshot = history
        let version = historyRevision
        nextHistoryWriteID &+= 1
        let writeID = nextHistoryWriteID
        latestHistoryWriteID = writeID
        let fileName = Self.historyFileName
        if wait {
            let outcome = Self.ioQueue.sync { Self.writeHistoryWork(snapshot, fileName: fileName) }
            completeHistoryWrite(writeID: writeID, version: version, outcome: outcome)
        } else {
            Self.ioQueue.async { [weak self] in
                let outcome = Self.writeHistoryWork(snapshot, fileName: fileName)
                Task { @MainActor [weak self] in
                    self?.completeHistoryWrite(writeID: writeID, version: version, outcome: outcome)
                }
            }
        }
    }
}

// MARK: - 输入面板

/// 带标题的输入框
private struct TextInputPanel: View {
    let title: String
    @Binding var text: String
    var isPrimaryInput = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            InputTextEditor(text: $text, placeholder: "\(title)内容…", isPrimaryInput: isPrimaryInput)
        }
    }
}

// MARK: - 历史记录面板

/// 历史记录弹层：列出已保存的对比，点击载入、重命名或删除
private struct TextDiffHistoryPanel: View {
    let entries: [TextDiffHistoryEntry]
    let onRestore: (TextDiffHistoryEntry) -> Void
    let onRename: (TextDiffHistoryEntry) -> Void
    let onDelete: (TextDiffHistoryEntry) -> Void
    let onClear: () -> Void
    let onDismissed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("历史记录")
                    .font(.headline)
                Text("\(entries.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !entries.isEmpty {
                    Button("清空") { onClear() }
                        .controlSize(.small)
                        .help("清空全部历史记录")
                }
            }

            Divider()

            if entries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("暂无历史记录")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("点击「保存历史」或切换工具时自动记录")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(entries) { entry in
                            TextDiffHistoryRow(
                                entry: entry,
                                onRestore: { onRestore(entry) },
                                onRename: { onRename(entry) },
                                onDelete: { onDelete(entry) }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Divider()
            Text("草稿与历史以本地明文文件保存在应用数据目录")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onDisappear { onDismissed() }
    }
}

/// 单条历史记录：名称 + 时间 + 原文/新文首行预览，点击载入
private struct TextDiffHistoryRow: View {
    let entry: TextDiffHistoryEntry
    let onRestore: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Button(action: onRestore) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(entry.displayName)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        Text(entry.createdAt.formatted(date: .numeric, time: .shortened))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    HistoryPreviewLine(label: "原文", text: entry.oldPreview, color: .red)
                    HistoryPreviewLine(label: "新文", text: entry.newPreview, color: .green)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(CardBackground(cornerRadius: 6))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("载入这条历史记录")

            VStack(spacing: 2) {
                Button(action: onRename) {
                    Image(systemName: "pencil")
                        .foregroundStyle(.secondary)
                }
                .help("重命名这条记录")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
                }
                .help("删除这条记录")
            }
            .buttonStyle(.borderless)
            .padding(.top, 4)
        }
    }
}

/// 历史记录中的单行预览
private struct HistoryPreviewLine: View {
    let label: String
    let text: String
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(color)
                .frame(width: 26, alignment: .leading)
            Text(text)
                .font(.system(.caption, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

// MARK: - diff 展示

/// diff 视图：按显示模式切换并排（左右两列）或统一（单列线性）
private struct DiffView: View {
    let operations: [TextDiff.Operation]
    let mode: TextDiffTool.DisplayMode

    var body: some View {
        // GeometryReader 显式撑满：ScrollView 在 SwiftUI 中有按内容尺寸渲染的倾向（布局坑）
        GeometryReader { geometry in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(spacing: 0) {
                    ForEach(operations.indices, id: \.self) { index in
                        let op = operations[index]
                        switch mode {
                        case .sideBySide:
                            DiffRow(operation: op)
                        case .unified:
                            UnifiedDiffRow(operation: op)
                        }
                    }
                }
                .frame(minWidth: geometry.size.width, alignment: .leading)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(CardBackground())
            .overlay {
                if operations.isEmpty {
                    Text("输入内容后自动对比")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

/// 单行并排 diff：左列显示原文（删除红底），右列显示新文（新增绿底）
private struct DiffRow: View {
    let operation: TextDiff.Operation

    var body: some View {
        // 外层 HStack 必须 maxWidth: .infinity，否则整行只按内容宽度渲染（红/绿背景不铺满）
        HStack(spacing: 0) {
            // 左列：行号 + 原文（占一半宽）
            HStack(spacing: 0) {
                Text(operation.oldLineNumber.map { "\($0)" } ?? "")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .frame(width: 34, alignment: .trailing)
                Text(operation.oldLine ?? "")
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 1)
            .padding(.horizontal, 6)
            .background(operation.kind == .delete ? Color.red.opacity(0.25) : Color.clear)

            // 分隔线
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 1)

            // 右列：行号 + 新文（占一半宽）
            HStack(spacing: 0) {
                Text(operation.newLineNumber.map { "\($0)" } ?? "")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
                    .frame(width: 34, alignment: .trailing)
                Text(operation.newLine ?? "")
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 1)
            .padding(.horizontal, 6)
            .background(operation.kind == .insert ? Color.green.opacity(0.25) : Color.clear)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 18)
        .textSelection(.enabled)
    }
}

/// 单行统一 diff：旧行号 + 新行号 + 标记（空格/−/+）+ 行内容
private struct UnifiedDiffRow: View {
    let operation: TextDiff.Operation

    /// 行内容：删除取原文，新增取新文，相同取原文
    private var line: String {
        switch operation.kind {
        case .delete: return operation.oldLine ?? ""
        case .insert: return operation.newLine ?? ""
        case .equal: return operation.oldLine ?? operation.newLine ?? ""
        }
    }

    /// 行首标记
    private var marker: String {
        switch operation.kind {
        case .delete: return "−"
        case .insert: return "+"
        case .equal: return " "
        }
    }

    /// 行背景色
    private var background: Color {
        switch operation.kind {
        case .delete: return Color.red.opacity(0.25)
        case .insert: return Color.green.opacity(0.25)
        case .equal: return Color.clear
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(operation.oldLineNumber.map { "\($0)" } ?? "")
                .font(.caption2.monospaced())
                .foregroundStyle(.tertiary)
                .frame(width: 34, alignment: .trailing)
            Text(operation.newLineNumber.map { "\($0)" } ?? "")
                .font(.caption2.monospaced())
                .foregroundStyle(.tertiary)
                .frame(width: 34, alignment: .trailing)
            Text(marker)
                .font(.caption.monospaced())
                .foregroundStyle(marker == " " ? Color.secondary : operation.kind == .delete ? Color.red : Color.green)
                .frame(width: 18)
            Text(line)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 1)
        .padding(.horizontal, 6)
        .background(background)
        .frame(maxWidth: .infinity)
        .frame(height: 18)
        .textSelection(.enabled)
    }
}
