//
//  HTMLEntityTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - HTML 实体编解码工具

/// HTML 实体编解码：编码 / 解码 + 引号转义选项（200ms 防抖 + 大文本后台）
struct HTMLEntityTool: View {
    /// 编码方向
    enum Direction: String, CaseIterable, Sendable {
        case encode = "编码"
        case decode = "解码"
    }

    @State private var model = HTMLEntityToolModel()

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("方向", selection: $model.direction) {
                    ForEach(Direction.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160)

                Toggle("转义引号", isOn: $model.escapeQuotes)
                    .toggleStyle(.checkbox)
                    .disabled(model.direction == .decode)

                Spacer(minLength: 0)
            }

            InputTextEditor(text: $model.input, placeholder: model.direction == .encode ? "输入要编码的文本…" : "输入含 HTML 实体的文本…", isPrimaryInput: true)
                .frame(height: 150)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }
                .onChange(of: model.direction) { _, _ in model.scheduleCompute() }
                .onChange(of: model.escapeQuotes) { _, _ in model.scheduleCompute() }

            OutputSection(text: model.output, label: "结果", isPrimaryOutput: true)
                .frame(maxHeight: .infinity)
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct HTMLEntityRequest: Sendable {
    let text: String
    let direction: HTMLEntityTool.Direction
    let escapeQuotes: Bool
}

/// HTML 实体工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class HTMLEntityToolModel {
    var input = "<b>你好 & 世界</b>"
    var direction = HTMLEntityTool.Direction.encode
    var escapeQuotes = true
    private(set) var output = ""

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<HTMLEntityRequest, String> { request, isCancelled in
        guard !isCancelled() else { return "" }
        return HTMLEntityToolModel.compute(request.text, direction: request.direction, escapeQuotes: request.escapeQuotes)
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        output = ""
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
            output = ""
            return
        }
        if text.utf8.count > 16 * 1024 {
            worker.submit(HTMLEntityRequest(text: text, direction: direction, escapeQuotes: escapeQuotes)) { [weak self] result in
                guard let self, self.computeGeneration == generation else { return }
                self.output = result
            }
        } else {
            guard computeGeneration == generation else { return }
            output = HTMLEntityToolModel.compute(text, direction: direction, escapeQuotes: escapeQuotes)
        }
    }

    nonisolated private static func compute(_ text: String, direction: HTMLEntityTool.Direction, escapeQuotes: Bool) -> String {
        switch direction {
        case .encode:
            return HTMLEntity.encode(text, options: escapeQuotes ? .escapeQuotes : .noQuotes)
        case .decode:
            return HTMLEntity.decode(text)
        }
    }
}
