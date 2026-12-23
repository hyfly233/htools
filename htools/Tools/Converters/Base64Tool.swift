//
//  Base64Tool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - Base64 编解码工具

/// Base64 编解码：标准 / URL 安全两种模式，输入即转换（200ms 防抖）
struct Base64Tool: View {
    /// 编码方向
    enum Direction: String, CaseIterable, Sendable {
        case encode = "编码"
        case decode = "解码"
    }

    /// 编码模式
    enum Mode: String, CaseIterable, Sendable {
        case standard = "标准"
        case urlSafe = "URL 安全"
    }

    @State private var model = Base64ToolModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("方向", selection: $model.direction) {
                    ForEach(Direction.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160)

                Picker("模式", selection: $model.mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)

                Spacer(minLength: 0)
            }

            InputTextEditor(text: $model.input, placeholder: model.direction == .encode ? "输入要编码的文本…" : "输入 Base64 字符串…", isPrimaryInput: true)
                .frame(height: 150)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }
                .onChange(of: model.direction) { _, _ in model.scheduleCompute() }
                .onChange(of: model.mode) { _, _ in model.scheduleCompute() }

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            OutputSection(text: model.output, label: "结果", isPrimaryOutput: true)
                .frame(maxHeight: .infinity)
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct Base64Request: Sendable {
    let text: String
    let direction: Base64Tool.Direction
    let mode: Base64Tool.Mode
}

private struct Base64Result: Sendable {
    let output: String
    let error: String?
}

/// Base64 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class Base64ToolModel {
    var input = ""
    var direction = Base64Tool.Direction.encode
    var mode = Base64Tool.Mode.standard
    var output = ""
    var errorMessage: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<Base64Request, Base64Result> { request, isCancelled in
        guard !isCancelled() else { return Base64Result(output: "", error: nil) }
        let (result, error) = Base64ToolModel.compute(request.text, direction: request.direction, mode: request.mode)
        return Base64Result(output: result, error: error)
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        output = ""
        errorMessage = nil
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
            errorMessage = nil
            return
        }
        if text.utf8.count > 256 * 1024 {
            worker.submit(Base64Request(text: text, direction: direction, mode: mode)) { [weak self] result in
                guard let self, self.computeGeneration == generation else { return }
                self.output = result.output
                self.errorMessage = result.error
            }
        } else {
            guard computeGeneration == generation else { return }
            (output, errorMessage) = Base64ToolModel.compute(text, direction: direction, mode: mode)
        }
    }

    nonisolated private static func compute(_ text: String, direction: Base64Tool.Direction, mode: Base64Tool.Mode) -> (String, String?) {
        switch direction {
        case .encode:
            return (mode == .standard ? Base64.encode(text) : Base64.encodeURLSafe(text), nil)
        case .decode:
            let decoded = mode == .standard ? Base64.decode(text) : Base64.decodeURLSafe(text)
            if let decoded {
                return (decoded, nil)
            }
            return ("", "解码失败：输入不是合法的 Base64 或结果不是 UTF-8 文本")
        }
    }
}
