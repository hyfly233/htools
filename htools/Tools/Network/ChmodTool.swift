//
//  ChmodTool.swift
//  htools
//
//  Created by fly hy on 8/8/26.
//

import SwiftUI
import HLogic

// MARK: - CHMOD 权限计算工具

/// CHMOD 权限：数字 ↔ 符号双向转换
struct ChmodTool: View {
    @State private var numericInput = "755"
    @State private var symbolicInput = "rwxr-xr-x"

    /// 数字输入解析与转换（单一派生来源）
    private var numericConversion: (result: String, error: String?) {
        let trimmed = numericInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("—", nil) }
        let isDigits = trimmed.utf8.allSatisfy { $0 >= 0x30 && $0 <= 0x37 }
        guard isDigits, let numeric = Int(trimmed) else {
            return ("—", ChmodCalculator.ParseError.invalidNumeric.localizedDescription)
        }
        do {
            return (try ChmodCalculator.toSymbolic(numeric), nil)
        } catch {
            return ("—", error.localizedDescription)
        }
    }

    /// 符号输入解析与转换（三位补零）
    private var symbolicConversion: (result: String, error: String?) {
        let trimmed = symbolicInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("—", nil) }
        do {
            let numeric = try ChmodCalculator.toNumeric(trimmed)
            return (String(format: "%03d", numeric), nil)
        } catch {
            return ("—", error.localizedDescription)
        }
    }

    var body: some View {
        let numeric = numericConversion
        let symbolic = symbolicConversion
        VStack(alignment: .leading, spacing: 16) {
            // 数字 → 符号
            VStack(alignment: .leading, spacing: 8) {
                Text("数字 → 符号")
                    .font(.headline)
                HStack {
                    TextField("如 755", text: $numericInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 160)
                    Text("→")
                        .foregroundStyle(.secondary)
                    Text(numeric.result)
                        .font(.system(.body, design: .monospaced).bold())
                        .textSelection(.enabled)
                    Spacer()
                }
                if let numericError = numeric.error {
                    Text(numericError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Divider()

            // 符号 → 数字
            VStack(alignment: .leading, spacing: 8) {
                Text("符号 → 数字")
                    .font(.headline)
                HStack {
                    TextField("如 rwxr-xr-x", text: $symbolicInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 220)
                    Text("→")
                        .foregroundStyle(.secondary)
                    Text(symbolic.result)
                        .font(.system(.body, design: .monospaced).bold())
                        .textSelection(.enabled)
                    Spacer()
                }
                if let symbolicError = symbolic.error {
                    Text(symbolicError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            // 权限说明
            VStack(alignment: .leading, spacing: 4) {
                Text("权限说明")
                    .font(.headline)
                Text("r=读(4)  w=写(2)  x=执行(1)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("三位数字 = 属主 / 属组 / 其他")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(CardBackground())

            Spacer()
        }
    }
}
