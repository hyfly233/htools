//
//  RegexTesterTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - 正则测试器工具

/// 正则测试：模式 + 文本 → 匹配列表（含捕获组），flags 可切换
struct RegexTesterTool: View {
    @State private var model = RegexTesterToolModel()

    private static func listHeight(for matches: [RegexTester.Match]) -> CGFloat {
        let rowsHeight = matches.reduce(CGFloat(0)) { total, match in
            total + (match.groups.isEmpty ? 30 : 46)
        }
        let spacing = matches.count > 1 ? CGFloat(matches.count - 1) * 4 : 0
        return min(max(rowsHeight + spacing + 20, 30), 320)
    }

    var body: some View {
        @Bindable var model = model
        let matches = model.matches
        VStack(alignment: .leading, spacing: 12) {
            // 模式输入
            HStack {
                Text("模式")
                    .foregroundStyle(.secondary)
                TextField("正则表达式", text: $model.pattern)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onChange(of: model.pattern) { _, _ in model.scheduleCompute() }
            }

            // flags
            HStack {
                Toggle("忽略大小写", isOn: $model.caseInsensitive)
                    .toggleStyle(.checkbox)
                    .onChange(of: model.caseInsensitive) { _, _ in model.scheduleCompute() }
                Toggle("多行", isOn: $model.multiline)
                    .toggleStyle(.checkbox)
                    .onChange(of: model.multiline) { _, _ in model.scheduleCompute() }
                Spacer()
                Text(model.matchCountText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // 测试文本
            InputTextEditor(text: $model.text, placeholder: "输入要匹配的文本…", isPrimaryInput: true)
                .frame(height: 130)
                .onChange(of: model.text) { _, _ in model.scheduleCompute() }

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }

            // 匹配列表：LazyVStack + 按行高估算容器高度
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if matches.isEmpty, model.errorMessage == nil {
                        Text("无匹配")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    } else {
                        ForEach(Array(matches.enumerated()), id: \.offset) { index, match in
                            MatchRow(index: index, match: match)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: Self.listHeight(for: matches))
            .background(CardBackground())

            Spacer(minLength: 0)
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct RegexRequest: Sendable {
    let pattern: String
    let text: String
    let caseInsensitive: Bool
    let multiline: Bool
}

private struct RegexResponse: Sendable {
    let search: RegexTester.SearchResult?
    let error: String?
}

/// 正则工具状态：@Observable 引用类型，允许后台任务回写（M4）
/// 用户输入的正则始终在后台线程匹配，避免灾难性回溯冻结主线程
@MainActor
@Observable
final class RegexTesterToolModel {
    var pattern = #"\d+"#
    var text = "订单号: 1001, 2002, 3003"
    var caseInsensitive = false
    var multiline = false
    private(set) var matches: [RegexTester.Match] = []
    private(set) var errorMessage: String?
    private(set) var truncated = false

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<RegexRequest, RegexResponse> { request, isCancelled in
        guard !isCancelled() else { return RegexResponse(search: nil, error: nil) }
        do {
            let result = try RegexTester.search(
                pattern: request.pattern,
                in: request.text,
                caseInsensitive: request.caseInsensitive,
                multiline: request.multiline,
                shouldCancel: isCancelled
            )
            return RegexResponse(search: result, error: nil)
        } catch {
            return RegexResponse(search: nil, error: error.localizedDescription)
        }
    }

    var matchCountText: String {
        let base = "\(matches.count) 个匹配"
        return truncated ? "\(base)（已达上限）" : base
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        computeTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            compute(generation: generation)
        }
    }

    func cancel() {
        computeGeneration &+= 1
        computeTask?.cancel()
        worker.cancel()
    }

    private func compute(generation: Int) {
        guard !pattern.isEmpty else {
            worker.cancel()
            matches = []
            truncated = false
            errorMessage = nil
            return
        }
        let request = RegexRequest(
            pattern: pattern,
            text: text,
            caseInsensitive: caseInsensitive,
            multiline: multiline
        )
        worker.submit(request) { [weak self] response in
            guard let self, self.computeGeneration == generation else { return }
            if response.search?.cancelled == true { return }
            self.matches = response.search?.matches ?? []
            self.truncated = response.search?.truncated ?? false
            self.errorMessage = response.error
        }
    }
}

// MARK: - 匹配行

/// 单条匹配展示：序号 + 匹配文本 + 捕获组
private struct MatchRow: View {
    let index: Int
    let match: RegexTester.Match

    private static let maxDisplayCharacters = 2_000

    private var displayText: String {
        let prefix = match.text.prefix(Self.maxDisplayCharacters)
        return prefix.endIndex == match.text.endIndex ? match.text : String(prefix) + "…"
    }

    private var displayGroups: String? {
        guard !match.groups.isEmpty else { return nil }
        var result = ""
        var remaining = Self.maxDisplayCharacters
        for (offset, group) in match.groups.enumerated() {
            guard remaining > 0 else {
                result += "…"
                break
            }
            let raw = group ?? "(空)"
            let rawPrefix = raw.prefix(500)
            let shown = rawPrefix.endIndex == raw.endIndex ? raw : String(rawPrefix) + "…"
            let separator = result.isEmpty ? "" : "  "
            let piece = "\(separator)组\(offset + 1): \(shown)"
            if piece.count > remaining {
                result += String(piece.prefix(remaining)) + "…"
                remaining = 0
                break
            }
            result += piece
            remaining -= piece.count
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("#\(index + 1)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Text(displayText)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .textSelection(.enabled)
            }
            if let groups = displayGroups {
                Text(groups)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
