//
//  URLCodecTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - URL 编码/解码工具

/// URL 百分号编码：整体 URL 模式 / 查询参数模式，输入即转换（200ms 防抖）
struct URLCodecTool: View {
    /// 编码方向
    enum Direction: String, CaseIterable, Sendable {
        case encode = "编码"
        case decode = "解码"
    }

    /// 编码模式
    enum Mode: String, CaseIterable, Sendable {
        case whole = "整体 URL"
        case query = "查询参数"
    }

    @State private var model = URLCodecToolModel()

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

            InputTextEditor(text: $model.input, placeholder: model.direction == .encode ? "输入要编码的文本…" : "输入百分号编码的 URL…", isPrimaryInput: true)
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

private struct URLCodecRequest: Sendable {
    let text: String
    let direction: URLCodecTool.Direction
    let mode: URLCodecTool.Mode
}

private struct URLCodecResult: Sendable {
    let output: String
    let error: String?
}

/// URL 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class URLCodecToolModel {
    var input = ""
    var direction = URLCodecTool.Direction.encode
    var mode = URLCodecTool.Mode.whole
    var output = ""
    var errorMessage: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<URLCodecRequest, URLCodecResult> { request, isCancelled in
        guard !isCancelled() else { return URLCodecResult(output: "", error: nil) }
        let (result, error) = URLCodecToolModel.compute(request.text, direction: request.direction, mode: request.mode)
        return URLCodecResult(output: result, error: error)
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
        let threshold = mode == .query ? 64 * 1024 : 256 * 1024
        if text.utf8.count > threshold {
            worker.submit(URLCodecRequest(text: text, direction: direction, mode: mode)) { [weak self] result in
                guard let self, self.computeGeneration == generation else { return }
                self.output = result.output
                self.errorMessage = result.error
            }
        } else {
            guard computeGeneration == generation else { return }
            (output, errorMessage) = URLCodecToolModel.compute(text, direction: direction, mode: mode)
        }
    }

    nonisolated private static func compute(_ text: String, direction: URLCodecTool.Direction, mode: URLCodecTool.Mode) -> (String, String?) {
        switch direction {
        case .encode:
            let result = mode == .whole ? URLCodec.encode(text) : URLCodec.encodeQuery(text)
            return (result, nil)
        case .decode:
            let decoded = mode == .whole ? URLCodec.decode(text) : URLCodec.decodeQuery(text)
            if let decoded {
                return (decoded, nil)
            }
            return ("", "解码失败：输入含非法百分号序列或解码结果不是 UTF-8")
        }
    }
}
