//
//  YamlConverterTool.swift
//  htools
//
//  Created by fly hy on 8/5/26.
//

import SwiftUI
import HLogic

// MARK: - JSON ↔ YAML 转换工具

/// JSON ↔ YAML 互转：方向可选，输入即转换（200ms 防抖 + 大文本后台）
struct YamlConverterTool: View {
    /// 转换方向
    enum Direction: String, CaseIterable, Sendable {
        case jsonToYaml = "JSON → YAML"
        case yamlToJson = "YAML → JSON"
    }

    @State private var model = YamlConverterToolModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("方向", selection: $model.direction) {
                    ForEach(Direction.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 260)

                Spacer(minLength: 0)
                Text("YAML 子集：block 映射/序列、注释、标量类型")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            InputTextEditor(text: $model.input, placeholder: model.direction == .jsonToYaml ? "输入 JSON…" : "输入 YAML…", isPrimaryInput: true)
                .frame(height: 180)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }
                .onChange(of: model.direction) { _, _ in model.scheduleCompute() }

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

private struct YamlConverterRequest: Sendable {
    let text: String
    let direction: YamlConverterTool.Direction
}

private struct YamlConverterResult: Sendable {
    let output: String
    let error: String?
}

/// YAML 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class YamlConverterToolModel {
    var input = ""
    var direction = YamlConverterTool.Direction.jsonToYaml
    var output = ""
    var errorMessage: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<YamlConverterRequest, YamlConverterResult> { request, isCancelled in
        guard !isCancelled() else { return YamlConverterResult(output: "", error: nil) }
        let (result, error) = YamlConverterToolModel.compute(request.text, direction: request.direction)
        return YamlConverterResult(output: result, error: error)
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
        guard !text.trimmed.isEmpty else {
            output = ""
            errorMessage = nil
            return
        }
        if text.utf8.count > 8 * 1024 {
            worker.submit(YamlConverterRequest(text: text, direction: direction)) { [weak self] result in
                guard let self, self.computeGeneration == generation else { return }
                self.output = result.output
                self.errorMessage = result.error
            }
        } else {
            guard computeGeneration == generation else { return }
            (output, errorMessage) = YamlConverterToolModel.compute(text, direction: direction)
        }
    }

    nonisolated private static func compute(_ text: String, direction: YamlConverterTool.Direction) -> (String, String?) {
        do {
            switch direction {
            case .jsonToYaml:
                return (try YamlConverter.jsonToYaml(text), nil)
            case .yamlToJson:
                return (try YamlConverter.yamlToJson(text), nil)
            }
        } catch {
            return ("", error.localizedDescription)
        }
    }
}
