//
//  HmacCalculatorTool.swift
//  htools
//
//  Created by fly hy on 8/5/26.
//

import SwiftUI
import HLogic

// MARK: - HMAC 计算工具

/// HMAC 生成：消息 + 密钥 → SHA-256 / SHA-512 摘要
struct HmacCalculatorTool: View {
    @State private var model = HmacCalculatorToolModel()

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            // 参数区
            VStack(alignment: .leading, spacing: 8) {
                Text("消息")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                InputTextEditor(text: $model.message, placeholder: "要计算 HMAC 的消息…", isPrimaryInput: true)
                    .frame(height: 110)
                    .onChange(of: model.message) { _, _ in model.scheduleCompute() }
                HStack(spacing: 8) {
                    Text("密钥")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    SecureField("HMAC 密钥", text: $model.key)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: model.key) { _, _ in model.scheduleCompute() }
                }
                HStack(spacing: 8) {
                    Text("算法")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    Picker("算法", selection: $model.algorithm) {
                        ForEach(HmacCalculator.Algorithm.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .onChange(of: model.algorithm) { _, _ in model.scheduleCompute() }

                    Text("输出")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Picker("输出", selection: $model.output) {
                        ForEach(HmacCalculator.OutputFormat.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .onChange(of: model.output) { _, _ in model.scheduleCompute() }

                    Spacer(minLength: 0)
                }
            }

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            // 结果
            OutputSection(text: model.result, label: "HMAC 摘要", isPrimaryOutput: true)
                .frame(maxHeight: .infinity)
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct HmacRequest: Sendable {
    let message: String
    let key: String
    let algorithm: HmacCalculator.Algorithm
    let output: HmacCalculator.OutputFormat
}

private struct HmacResult: Sendable {
    let result: String
    let error: String?
}

/// HMAC 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class HmacCalculatorToolModel {
    var message = ""
    var key = ""
    var algorithm = HmacCalculator.Algorithm.sha256
    var output = HmacCalculator.OutputFormat.hex
    private(set) var result = ""
    private(set) var errorMessage: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<HmacRequest, HmacResult> { request, isCancelled in
        guard !isCancelled() else { return HmacResult(result: "", error: nil) }
        let (result, error) = HmacCalculatorToolModel.compute(
            message: request.message,
            key: request.key,
            algorithm: request.algorithm,
            output: request.output
        )
        return HmacResult(result: result, error: error)
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        result = ""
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
        let message = message
        guard !message.isEmpty else {
            result = ""
            errorMessage = nil
            return
        }
        if message.utf8.count > 256 * 1024 {
            worker.submit(HmacRequest(message: message, key: key, algorithm: algorithm, output: output)) { [weak self] outcome in
                guard let self, self.computeGeneration == generation else { return }
                self.result = outcome.result
                self.errorMessage = outcome.error
            }
        } else {
            guard computeGeneration == generation else { return }
            (result, errorMessage) = HmacCalculatorToolModel.compute(message: message, key: key, algorithm: algorithm, output: output)
        }
    }

    nonisolated private static func compute(
        message: String,
        key: String,
        algorithm: HmacCalculator.Algorithm,
        output: HmacCalculator.OutputFormat
    ) -> (String, String?) {
        do {
            return (try HmacCalculator.hmac(message: message, key: key, algorithm: algorithm, output: output), nil)
        } catch {
            return ("", error.localizedDescription)
        }
    }
}
