//
//  BaseNumberTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - 数字进制转换工具

/// 数字进制转换：2/8/10/16 进制互转（UInt64 范围）
struct BaseNumberTool: View {
    @State private var input = "255"
    @State private var fromBase = 10
    @State private var toBase = 16

    /// 支持进制的选项
    private static let bases = [2, 8, 10, 16]

    /// 输入校验错误（从转换结果派生，不额外存取状态）
    private var errorMessage: String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if BaseNumber.convert(trimmed, from: fromBase, to: fromBase) == nil {
            return "无法转换：输入含非法字符（\(fromBase) 进制下）或超出 UInt64 范围"
        }
        return nil
    }

    /// 常用进制转换结果（目标进制排第一，其余按进制排序）
    private var rows: [(base: Int, value: String)] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let ordered = [toBase] + Self.bases.filter { $0 != toBase }
        return ordered.compactMap { base in
            guard let value = BaseNumber.convert(trimmed, from: fromBase, to: base) else { return nil }
            return (base, value)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 进制选择：两个 Picker 紧挨着放左侧，不要各占半屏（之前 maxWidth: .infinity 把
            // “源进制”和“目标进制”拉到了窗口两端）
            HStack(spacing: 8) {
                Text("源进制")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Picker("源进制", selection: $fromBase) {
                    ForEach(Self.bases, id: \.self) { Text("\($0) 进制") }
                }
                .labelsHidden()
                .frame(width: 110)

                Text("→")
                    .foregroundStyle(.tertiary)

                Text("目标进制")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Picker("目标进制", selection: $toBase) {
                    ForEach(Self.bases, id: \.self) { Text("\($0) 进制") }
                }
                .labelsHidden()
                .frame(width: 110)

                Spacer(minLength: 0)
            }

            InputTextEditor(text: $input, placeholder: "输入数字…", isPrimaryInput: true)
                .frame(height: 100)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            // 转换结果（目标进制 + 常用进制一览）；无结果时不显示空卡片
            let conversions = rows
            if !conversions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(conversions, id: \.base) { row in
                        CopyableValueRow(label: "\(row.base) 进制", value: row.value)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CardBackground())
            }

            Spacer()
        }
    }
}
