//
//  PercentageTool.swift
//  htools
//
//  Created by fly hy on 8/8/26.
//

import SwiftUI
import HLogic

// MARK: - 百分比计算器工具

/// 百分比计算：百分比 / 部分 / 整体 / 变化率 四种模式
struct PercentageTool: View {
    /// 计算模式
    enum Mode: String, CaseIterable {
        case percent = "求百分比"
        case part = "求部分"
        case whole = "求整体"
        case change = "变化率"
    }

    @State private var mode: Mode = .percent
    @State private var inputA = ""
    @State private var inputB = ""
    @State private var result = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("模式", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 320)
                .onChange(of: mode) { _, _ in compute() }
                Spacer(minLength: 0)
            }

            // 输入区
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(labelA)
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .trailing)
                    TextField("", text: $inputA)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .accessibilityLabel(labelA)
                        .onChange(of: inputA) { _, _ in compute() }
                }
                HStack {
                    Text(labelB)
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .trailing)
                    TextField("", text: $inputB)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .accessibilityLabel(labelB)
                        .onChange(of: inputB) { _, _ in compute() }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            OutputSection(
                text: result,
                label: "结果",
                emptyHint: errorMessage == nil ? "等待输入…" : "无法计算，请检查输入",
                isPrimaryOutput: true
            )
            .frame(maxHeight: .infinity)
        }
        .onAppear { compute() }
    }

    /// 输入标签
    private var labelA: String {
        switch mode {
        case .percent: "部分"
        case .part: "百分比 %"
        case .whole: "部分"
        case .change: "旧值"
        }
    }

    private var labelB: String {
        switch mode {
        case .percent: "整体"
        case .part: "整体"
        case .whole: "百分比 %"
        case .change: "新值"
        }
    }

    /// 计算
    private func compute() {
        let trimmedA = inputA.trimmed
        let trimmedB = inputB.trimmed
        guard !trimmedA.isEmpty || !trimmedB.isEmpty else {
            result = ""
            errorMessage = nil
            return
        }
        // 非空字段独立校验，避免另一侧为空时吞掉错误
        if !trimmedA.isEmpty {
            guard let value = Double(trimmedA), value.isFinite else {
                result = ""
                errorMessage = "\(labelA)请输入有限数字"
                return
            }
        }
        if !trimmedB.isEmpty {
            guard let value = Double(trimmedB), value.isFinite else {
                result = ""
                errorMessage = "\(labelB)请输入有限数字"
                return
            }
        }
        guard let a = Double(trimmedA), let b = Double(trimmedB), a.isFinite, b.isFinite else {
            result = ""
            errorMessage = nil
            return
        }
        do {
            switch mode {
            case .percent:
                let v = try Percentage.calculate(part: a, whole: b)
                result = String(format: "%.2f %%", v)
            case .part:
                let v = try Percentage.part(percent: a, of: b)
                result = String(format: "%.2f", v)
            case .whole:
                let v = try Percentage.whole(part: a, percent: b)
                result = String(format: "%.2f", v)
            case .change:
                let v = try Percentage.change(from: a, to: b)
                result = String(format: "%+.2f %%", v)
            }
            errorMessage = nil
        } catch {
            result = ""
            errorMessage = error.localizedDescription
        }
    }
}
