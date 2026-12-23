//
//  JSONFormatterTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - JSON 格式化工具

/// JSON 格式化/压缩：缩进可选，输入即转换（200ms 防抖 + 大文本后台计算）
struct JSONFormatterTool: View {
    /// 操作模式
    enum Mode: String, CaseIterable, Sendable {
        case format = "格式化"
        case minify = "压缩"
    }

    @State private var model = JSONFormatterToolModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("模式", selection: $model.mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)

                if model.mode == .format {
                    Picker("缩进", selection: $model.indent) {
                        ForEach([2, 4], id: \.self) { Text("\($0) 空格") }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 160)
                }

                Spacer(minLength: 0)
            }

            InputTextEditor(text: $model.input, placeholder: "输入 JSON…", isPrimaryInput: true)
                .frame(height: 150)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }
                .onChange(of: model.mode) { _, _ in model.scheduleCompute() }
                .onChange(of: model.indent) { _, _ in model.scheduleCompute() }

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if let warning = model.warning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            OutputSection(text: model.output, label: "结果", isPrimaryOutput: true)
                .frame(maxHeight: .infinity)
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct JSONFormatterRequest: Sendable {
    let text: String
    let mode: JSONFormatterTool.Mode
    let indent: Int
}

private struct JSONFormatterResult: Sendable {
    let output: String
    let error: String?
    let warning: String?
}

/// JSON 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class JSONFormatterToolModel {
    var input = ""
    var mode = JSONFormatterTool.Mode.format
    var indent = 2
    var output = ""
    var errorMessage: String?
    private(set) var warning: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<JSONFormatterRequest, JSONFormatterResult> { request, isCancelled in
        guard !isCancelled() else { return JSONFormatterResult(output: "", error: nil, warning: nil) }
        let outcome = JSONFormatterToolModel.compute(request.text, mode: request.mode, indent: request.indent)
        return JSONFormatterResult(output: outcome.0, error: outcome.1, warning: outcome.2)
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        output = ""
        errorMessage = nil
        warning = nil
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
        guard !text.trimmed.isEmpty else {
            output = ""
            errorMessage = nil
            warning = nil
            return
        }
        if text.utf8.count > 16 * 1024 {
            worker.submit(JSONFormatterRequest(text: text, mode: mode, indent: indent)) { [weak self] result in
                guard let self, self.computeGeneration == generation else { return }
                self.output = result.output
                self.errorMessage = result.error
                self.warning = result.warning
            }
        } else {
            guard computeGeneration == generation else { return }
            let outcome = JSONFormatterToolModel.compute(text, mode: mode, indent: indent)
            output = outcome.0
            errorMessage = outcome.1
            warning = outcome.2
        }
    }

    nonisolated private static func compute(
        _ text: String,
        mode: JSONFormatterTool.Mode,
        indent: Int
    ) -> (String, String?, String?) {
        do {
            let output: JSONFormatter.Output
            switch mode {
            case .format:
                output = try JSONFormatter.formatAllowLossy(text, indent: indent)
            case .minify:
                output = try JSONFormatter.minifyAllowLossy(text)
            }
            return (output.text, nil, output.warning)
        } catch {
            return ("", error.localizedDescription, nil)
        }
    }
}
