//
//  TextStatisticsTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - 文本统计工具

/// 文本统计：字符/单词/行/字节/非空白 + 最频繁词 Top5（200ms 防抖 + 大文本后台计算）
struct TextStatisticsTool: View {
    @State private var model = TextStatisticsToolModel()

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            InputTextEditor(text: $model.input, placeholder: "输入要统计的文本…", isPrimaryInput: true)
                .frame(height: 140)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }

            // 统计结果
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 20) {
                    StatItem(label: "字符", value: "\(model.stats.characters)")
                    StatItem(label: "单词", value: "\(model.stats.words)")
                    StatItem(label: "行", value: "\(model.stats.lines)")
                    StatItem(label: "字节", value: "\(model.stats.bytes)")
                    StatItem(label: "非空白", value: "\(model.stats.nonWhitespaceCharacters)")
                }
                .padding(.bottom, 4)

                Divider()

                // 最频繁词 Top5：计算时缓存，body 不重复扫描/排序
                if !model.topWords.isEmpty {
                    Text("最频繁词")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(Array(model.topWords.enumerated()), id: \.offset) { index, item in
                        CopyableValueRow(label: "\(index + 1). \(item.count) 次", value: item.word, maxDisplayCharacters: 200)
                    }
                } else {
                    Text("输入文本后显示最频繁词统计")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardBackground())

            Spacer()
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct TextStatisticsRequest: Sendable {
    let text: String
}

private struct TextStatisticsResult: Sendable {
    let stats: TextStatistics
    let topWords: [TextStatistics.WordCount]
}

/// 文本统计状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class TextStatisticsToolModel {
    var input = ""
    private(set) var stats = TextStatistics.analyze("")
    private(set) var topWords: [TextStatistics.WordCount] = []

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<TextStatisticsRequest, TextStatisticsResult> { request, isCancelled in
        let result = TextStatistics.analyze(request.text, shouldCancel: isCancelled)
        return TextStatisticsResult(stats: result, topWords: result.topWords(limit: 5))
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
        let text = input
        guard !text.isEmpty else {
            worker.cancel()
            stats = TextStatistics.analyze("")
            topWords = []
            return
        }
        worker.submit(TextStatisticsRequest(text: text)) { [weak self] result in
            guard let self, self.computeGeneration == generation else { return }
            self.stats = result.stats
            self.topWords = result.topWords
        }
    }
}

// MARK: - 统计单项

/// 统计数字展示项
private struct StatItem: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.title3, design: .monospaced).bold())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
