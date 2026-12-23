//
//  PasswordGeneratorTool.swift
//  htools
//
//  Created by fly hy on 8/5/26.
//

import SwiftUI
import HLogic

// MARK: - 密码生成器工具

/// 密码生成：长度 + 字符集可选，熵与强度实时显示
struct PasswordGeneratorTool: View {
    @State private var length = 16
    @State private var useLowercase = true
    @State private var useUppercase = true
    @State private var useDigits = true
    @State private var useSymbols = true
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var copyMessage: String?

    /// 当前字符集选项
    private var options: PasswordGenerator.Option {
        var opts: PasswordGenerator.Option = []
        if useLowercase { opts.insert(.lowercase) }
        if useUppercase { opts.insert(.uppercase) }
        if useDigits { opts.insert(.digits) }
        if useSymbols { opts.insert(.symbols) }
        return opts
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 控制区
            HStack {
                Text("长度")
                    .foregroundStyle(.secondary)
                Stepper("\(length)", value: $length, in: 4...64)
                    .frame(width: 130)
                    .onChange(of: length) { _, _ in generate() }
                Spacer()
            }

            // 字符集
            HStack(spacing: 16) {
                Toggle("小写", isOn: $useLowercase).toggleStyle(.checkbox).onChange(of: useLowercase) { _, _ in generate() }
                Toggle("大写", isOn: $useUppercase).toggleStyle(.checkbox).onChange(of: useUppercase) { _, _ in generate() }
                Toggle("数字", isOn: $useDigits).toggleStyle(.checkbox).onChange(of: useDigits) { _, _ in generate() }
                Toggle("符号", isOn: $useSymbols).toggleStyle(.checkbox).onChange(of: useSymbols) { _, _ in generate() }
                Spacer()
            }

            // 生成结果
            HStack(spacing: 12) {
                Text(password)
                    .font(.system(.title3, design: .monospaced))
                    .privacySensitive()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(CardBackground())
                Button {
                    if copySensitiveToPasteboard(password) {
                        copyMessage = nil
                    } else {
                        copyMessage = "复制失败：无法写入剪贴板"
                    }
                } label: {
                    Label("复制", systemImage: "doc.on.doc")
                }
                .disabled(password.isEmpty)
                Button("重新生成") {
                    generate()
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if let copyMessage {
                Text(copyMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            // 强度分析
            let entropy = PasswordGenerator.entropy(length: length, charsetSize: PasswordGenerator.charsetSize(for: options))
            let strength = PasswordGenerator.strength(entropy: entropy)
            VStack(alignment: .leading, spacing: 6) {
                CopyableValueRow(label: "字符集大小", value: "\(PasswordGenerator.charsetSize(for: options))")
                CopyableValueRow(label: "熵", value: String(format: "%.1f bit", entropy))
                HStack {
                    Text("强度")
                        .foregroundStyle(.secondary)
                        .frame(width: 110, alignment: .leading)
                    Text(strength.rawValue)
                        .font(.system(.body, design: .monospaced).bold())
                        .foregroundStyle(strengthColor(strength))
                    Spacer()
                }
                .padding(.vertical, 2)
            }
            .padding(10)
            .background(CardBackground())

            Spacer()
        }
        .onAppear { generate() }
    }

    /// 生成密码
    private func generate() {
        copyMessage = nil
        do {
            password = try PasswordGenerator.generate(length: length, options: options)
            errorMessage = nil
        } catch {
            password = ""
            errorMessage = error.localizedDescription
        }
    }

    /// 强度颜色
    private func strengthColor(_ strength: PasswordGenerator.Strength) -> Color {
        switch strength {
        case .weak: .red
        case .medium: .orange
        case .strong: .green
        }
    }
}
