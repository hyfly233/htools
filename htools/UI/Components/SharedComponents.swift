//
//  SharedComponents.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import AppKit

// MARK: - 卡片背景

/// 卡片背景：浅色模式下 `textBackgroundColor` 与窗口同色，必须靠描边才看得见边界
///
/// 全工程唯一的卡片表面定义 —— 不要在工具里再手写 `RoundedRectangle` + `.fill`。
struct CardBackground: View {
    var cornerRadius: CGFloat = 8

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(nsColor: .textBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    // separatorColor 在浅色模式下几乎与背景同色，用 primary 透明度才能两种外观都看得见
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
            )
    }
}

// MARK: - 输入区

/// 多行输入编辑器：monospaced 字体，大文本性能好（NSTextView 后端）
struct InputTextEditor: View {
    @Binding var text: String
    var placeholder: String = "输入内容…"
    /// 是否注册 ⌘⌫ 清空快捷键；同一屏出现多个输入框时必须显式让主输入框占用
    var isPrimaryInput = false
    @State private var isComposing = false

    var body: some View {
        // NSTextView 包装：关闭智能引号/破折号/文本替换/拼写修正，防止代码与配置被静默改写
        PlainTextEditor(text: $text, isPrimaryInput: isPrimaryInput, isComposing: $isComposing)
            .padding(6)
            // 为右上角清空按钮预留空间，避免首行文字被遮挡
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(CardBackground())
            .overlay(alignment: .topTrailing) {
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                    .padding(6)
                    .accessibilityLabel("清空输入")
                    .help(isPrimaryInput ? "清空输入（⌘⌫）" : "清空输入")
                }
            }
            .overlay {
                if text.isEmpty && !isComposing {
                    Text(placeholder)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.top, 14)
                        .padding(.leading, 10)
                        .allowsHitTesting(false)
                }
            }
    }
}

// MARK: - 纯文本编辑器（关闭智能替换）

/// 自定义 NSTextView：仅在主输入框获得焦点时拦截 ⌘⌫ 清空，避免窗口级快捷键误清其它输入框
private final class CodeTextView: NSTextView {
    var isPrimaryInput = false

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if isPrimaryInput, flags == .command, event.keyCode == 51, window?.firstResponder === self {
            selectAll(nil)
            deleteBackward(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became, let coordinator = delegate as? PlainTextEditor.Coordinator {
            coordinator.resetFocusEnd()
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        // 先让 AppKit 完成 resigned 流程（提交/结束 IME），再同步待处理的外部文本
        let resigned = super.resignFirstResponder()
        if resigned, let coordinator = delegate as? PlainTextEditor.Coordinator {
            coordinator.handleFocusEnd(in: self)
        }
        return resigned
    }
}

/// NSTextView 包装：等宽字体、透明背景，关闭 macOS 默认智能标点/替换/拼写修正
private struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String
    var isPrimaryInput: Bool
    @Binding var isComposing: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.frame = NSRect(x: 0, y: 0, width: 320, height: 160)
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        let textView = CodeTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        textView.isPrimaryInput = isPrimaryInput
        textView.delegate = context.coordinator
        configure(textView)
        textView.string = text
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? CodeTextView else { return }
        context.coordinator.parent = self
        textView.isPrimaryInput = isPrimaryInput
        // 本视图由外部绑定更新；若与上次已同步内容一致，清理过期 pending 并返回
        guard text != context.coordinator.lastSyncedText else {
            context.coordinator.pendingExternalText = nil
            return
        }
        if textView.hasMarkedText() {
            // IME 组合期间暂存最新外部写入，待组合结束后在 delegate 中应用
            context.coordinator.pendingExternalText = text
            return
        }
        context.coordinator.pendingExternalText = nil
        context.coordinator.lastSyncedText = text
        context.coordinator.applyExternalText(text, to: textView)
    }

    /// 仅首次创建时配置；避免每次键入重设 font/containerSize 触发全文重排
    private func configure(_ textView: NSTextView) {
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainTextEditor
        var lastSyncedText: String
        var pendingExternalText: String?
        private var isApplyingExternalText = false
        private var didHandleFocusEnd = false

        init(_ parent: PlainTextEditor) {
            self.parent = parent
            self.lastSyncedText = parent.text
        }

        /// 新一次焦点会话开始时允许重新处理失焦同步
        func resetFocusEnd() {
            didHandleFocusEnd = false
        }

        /// 仅当绑定与 NSTextView 不一致时同步；组合期间暂存，失焦/结束时再应用最新绑定
        func handleFocusEnd(in textView: NSTextView) {
            guard !didHandleFocusEnd else { return }
            didHandleFocusEnd = true
            // 失焦时若 IME 仍有 marked text，先提交/解除标记，避免整段替换破坏输入上下文
            if textView.hasMarkedText() {
                textView.unmarkText()
            }
            if parent.isComposing {
                parent.isComposing = false
            }
            if pendingExternalText != nil {
                pendingExternalText = nil
                let target = parent.text
                lastSyncedText = target
                if textView.string != target {
                    applyExternalText(target, to: textView)
                }
            } else {
                let newText = textView.string
                lastSyncedText = newText
                if parent.text != newText {
                    parent.text = newText
                }
            }
        }

        func textDidBeginEditing(_ notification: Notification) {
            resetFocusEnd()
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            // IME 组合中的 marked text 不写入绑定，但通知占位符隐藏
            let marked = textView.hasMarkedText()
            if !isApplyingExternalText, parent.isComposing != marked {
                parent.isComposing = marked
            }
            guard !marked else { return }
            if pendingExternalText != nil {
                pendingExternalText = nil
                // 使用当前最新绑定值，而非组合期间捕获的旧 pending
                let target = parent.text
                lastSyncedText = target
                if textView.string != target {
                    applyExternalText(target, to: textView)
                }
                return
            }
            let newText = textView.string
            lastSyncedText = newText
            if parent.text != newText {
                parent.text = newText
            }
        }

        func textDidEndEditing(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            handleFocusEnd(in: textView)
        }

        func applyExternalText(_ newText: String, to textView: NSTextView) {
            let oldString = textView.string
            guard oldString != newText else { return }
            let oldSelection = textView.selectedRange()
            let fullRange = NSRange(location: 0, length: (oldString as NSString).length)
            isApplyingExternalText = true
            if textView.shouldChangeText(in: fullRange, replacementString: newText) {
                textView.replaceCharacters(in: fullRange, with: newText)
                textView.didChangeText()
            } else {
                textView.string = newText
            }
            isApplyingExternalText = false
            let newLength = (newText as NSString).length
            let location = min(oldSelection.location, newLength)
            let length = min(oldSelection.length, newLength - location)
            textView.setSelectedRange(NSRange(location: location, length: length))
            if parent.isComposing {
                // 外部同步完成后避免在 view update 期间直接改 @State，异步复位占位符状态
                DispatchQueue.main.async { [weak self] in
                    self?.parent.isComposing = false
                }
            }
        }
    }
}

// MARK: - 输出区

/// 只读输出区 + 复制按钮
struct OutputSection: View {
    /// 输出文本
    let text: String
    /// 标签（如 "结果"）
    var label: String = "结果"
    /// 空输入时的占位提示
    var emptyHint: String = "等待输入…"

    /// 渲染上限：超长输出只展示前缀，避免主线程排版整段文本；复制仍使用完整 text
    private static let maxRenderedCharacters = 30_000

    private var renderedText: String {
        let prefix = text.prefix(Self.maxRenderedCharacters)
        guard prefix.endIndex != text.endIndex else { return text }
        return String(prefix) + "\n…（内容较长，仅显示前 \(Self.maxRenderedCharacters) 个字符；复制按钮仍复制完整内容）"
    }
    /// 是否注册 ⌘⇧C 复制快捷键；同一屏出现多个输出区时必须显式让主输出区占用
    var isPrimaryOutput = false
    @State private var copyFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if copyFailed {
                    Text("复制失败：无法写入剪贴板")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if !text.isEmpty {
                    Button {
                        copyFailed = !copyToPasteboard(text)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                    }
                    .controlSize(.small)
                    .accessibilityLabel("复制结果")
                    .help(isPrimaryOutput ? "复制结果（⌘⇧C）" : "复制结果")
                    // 传 nil 取消注册：DateTime 这类一屏两个输出区的工具只能有一个占 ⌘⇧C
                    .keyboardShortcut(isPrimaryOutput ? KeyboardShortcut("c", modifiers: [.command, .shift]) : nil)
                }
            }
            .onChange(of: text) { _, _ in copyFailed = false }
            // 空态与真实输出必须长得不一样：占位用第三级色 + 常规字体，避免被当成结果读
            Group {
                if text.isEmpty {
                    Text(emptyHint)
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                } else {
                    ScrollView {
                        Text(renderedText)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .background(CardBackground())
        }
    }
}

// MARK: - 键值行

/// 单行键值展示 + 一键复制（Base64 结果、哈希值等）
struct CopyableValueRow: View {
    /// 键名（为空时隐藏 label 列）
    let label: String
    /// 值文本
    let value: String
    /// 值为空时的占位展示（不参与复制）
    var placeholder: String?
    /// 敏感值（如密码）：掩码显示，复制时标记为隐私剪贴板内容
    var isSensitive = false
    /// 仅用于展示的最大字符数（复制仍使用完整 value）
    var maxDisplayCharacters: Int?
    @State private var copyFailed = false

    private var displayText: String {
        if value.isEmpty { return placeholder ?? "" }
        if isSensitive { return "••••••••" }
        if let limit = maxDisplayCharacters, limit > 0 {
            let prefix = value.prefix(limit)
            if prefix.endIndex != value.endIndex {
                return String(prefix) + "…"
            }
        }
        return value
    }

    var body: some View {
        HStack {
            if !label.isEmpty {
                Text(label)
                    .foregroundStyle(.secondary)
                    .frame(width: 110, alignment: .leading)
            }
            Text(displayText)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(value.isEmpty ? .tertiary : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if copyFailed {
                Text("复制失败")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if !value.isEmpty {
                Button {
                    let succeeded: Bool
                    if isSensitive {
                        succeeded = copySensitiveToPasteboard(value)
                    } else {
                        succeeded = copyToPasteboard(value)
                    }
                    copyFailed = !succeeded
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("复制")
                .help(copyFailed ? "复制失败：无法写入剪贴板" : "复制")
            }
        }
        .padding(.vertical, 2)
        .onChange(of: value) { _, _ in copyFailed = false }
    }
}

// MARK: - 工具函数

/// 复制文本到剪贴板（NSPasteboard）；使用 writeObjects 原子替换，失败保留原内容
@discardableResult
func copyToPasteboard(_ text: String) -> Bool {
    let item = NSPasteboardItem()
    guard item.setString(text, forType: .string) else { return false }
    return NSPasteboard.general.writeObjects([item])
}

/// 复制敏感文本（如密码），标记 ConcealedType 并在 30 秒后自动清理（若用户期间未复制其他内容）
@discardableResult
func copySensitiveToPasteboard(_ text: String) -> Bool {
    let pasteboard = NSPasteboard.general
    let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    let markerType = NSPasteboard.PasteboardType("com.hyfly.htools.sensitive.\(UUID().uuidString)")
    let item = NSPasteboardItem()
    guard item.setString(text, forType: .string),
          item.setString("", forType: concealed),
          item.setString("1", forType: markerType),
          pasteboard.writeObjects([item]) else { return false }
    let changeCount = pasteboard.changeCount
    let box = PasteboardObserverBox()
    let clearIfUnchanged = {
        // 仅当仍是我们写入的敏感内容（唯一 marker 仍在且未被其它复制覆盖）才清理
        if pasteboard.changeCount == changeCount, pasteboard.data(forType: markerType) != nil {
            pasteboard.clearContents()
        }
        if let token = box.token {
            NotificationCenter.default.removeObserver(token)
            box.token = nil
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
        clearIfUnchanged()
    }
    // 应用退出时若内容未被覆盖也立即清理，避免敏感内容留在系统剪贴板
    box.token = NotificationCenter.default.addObserver(
        forName: NSApplication.willTerminateNotification,
        object: nil,
        // queue: nil 同步执行，避免退出时主队列尚未 drain 导致敏感内容残留
        queue: nil
    ) { _ in
        clearIfUnchanged()
    }
    return true
}

/// 持有剪贴板清理通知 token，避免每次复制泄漏多个观察者
private final class PasteboardObserverBox {
    var token: NSObjectProtocol?
}

/// 复制二进制数据到剪贴板（writeObjects 原子替换）
@discardableResult
func copyDataToPasteboard(_ data: Data, type: NSPasteboard.PasteboardType = .png) -> Bool {
    let item = NSPasteboardItem()
    item.setData(data, forType: type)
    return NSPasteboard.general.writeObjects([item])
}
