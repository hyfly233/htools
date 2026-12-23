//
//  HashCalculatorTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - Hash 计算工具

/// Hash 计算：MD5 / SHA1 / SHA256 实时摘要，一键复制
struct HashCalculatorTool: View {
    /// 哈希算法枚举
    enum Algorithm: String, CaseIterable, Sendable {
        case md5 = "MD5"
        case sha1 = "SHA-1"
        case sha256 = "SHA-256"
    }

    @State private var model = HashCalculatorToolModel()

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("输入")
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle("大写输出", isOn: $model.uppercase)
                    .toggleStyle(.checkbox)
            }

            InputTextEditor(text: $model.input, placeholder: "输入要计算摘要的文本…", isPrimaryInput: true)
                .frame(height: 140)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }

            // 各算法结果
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Algorithm.allCases, id: \.self) { algorithm in
                    CopyableValueRow(
                        label: algorithm.rawValue,
                        value: model.displayValue(for: algorithm)
                    )
                }
            }
            .padding(10)
            .background(CardBackground())

            Spacer()
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct HashRequest: Sendable {
    let text: String
}

/// Hash 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class HashCalculatorToolModel {
    var input = "hello world"
    var uppercase = false
    private(set) var results: [HashCalculatorTool.Algorithm: String] = [:]

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<HashRequest, [HashCalculatorTool.Algorithm: String]> { request, isCancelled in
        HashCalculatorToolModel.computeAll(request.text, isCancelled: isCancelled) ?? [:]
    }

    /// 按当前大小写设置展示摘要（大小写切换不重新计算）
    func displayValue(for algorithm: HashCalculatorTool.Algorithm) -> String {
        let hex = results[algorithm] ?? ""
        return uppercase ? hex.uppercased() : hex
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        results = [:]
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
            results = [:]
            return
        }
        if text.utf8.count > 512 * 1024 {
            worker.submit(HashRequest(text: text)) { [weak self] computed in
                guard let self, self.computeGeneration == generation else { return }
                self.results = computed
            }
        } else {
            guard computeGeneration == generation else { return }
            results = HashCalculatorToolModel.computeAll(text, isCancelled: { false }) ?? [:]
        }
    }

    /// 计算全部算法（nonisolated 供后台调用）；只做一次 UTF-8 编码，摘要之间可取消
    nonisolated private static func computeAll(
        _ text: String,
        isCancelled: () -> Bool = { false }
    ) -> [HashCalculatorTool.Algorithm: String]? {
        let data = Data(text.utf8)
        if isCancelled() { return nil }
        let md5 = HashCalculator.md5(data)
        if isCancelled() { return nil }
        let sha1 = HashCalculator.sha1(data)
        if isCancelled() { return nil }
        let sha256 = HashCalculator.sha256(data)
        return [.md5: md5, .sha1: sha1, .sha256: sha256]
    }
}
