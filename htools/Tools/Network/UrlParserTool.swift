//
//  UrlParserTool.swift
//  htools
//
//  Created by fly hy on 8/8/26.
//

import SwiftUI
import HLogic

// MARK: - URL 解析器工具

/// URL 拆解：scheme / host / port / path / query / fragment / 认证 + 查询参数
struct UrlParserTool: View {
    @State private var input = "https://user:pass@example.com:8080/path?q=1&lang=zh#sec"
    @State private var parsed: UrlParser.ParsedURL?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("URL", text: $input)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .onChange(of: input) { _, _ in parse() }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let parsed {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        // 基本信息
                        VStack(alignment: .leading, spacing: 4) {
                            CopyableValueRow(label: "协议", value: parsed.scheme)
                            CopyableValueRow(label: "主机", value: parsed.host)
                            CopyableValueRow(label: "端口", value: parsed.port.map { "\($0)" } ?? "", placeholder: "—")
                            CopyableValueRow(label: "路径", value: parsed.path)
                            CopyableValueRow(label: "查询", value: parsed.query ?? "", placeholder: "（无）")
                            CopyableValueRow(label: "片段", value: parsed.fragment ?? "", placeholder: "（无）")
                            CopyableValueRow(label: "用户名", value: parsed.username ?? "", placeholder: "（无）")
                            CopyableValueRow(label: "密码", value: parsed.password ?? "", placeholder: "（无）", isSensitive: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CardBackground())

                        // 查询参数：按原始顺序展示，保留重复 key 与空值
                        if !parsed.queryItems.isEmpty {
                            Text("查询参数")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(parsed.queryItems.enumerated()), id: \.offset) { _, item in
                                    CopyableValueRow(
                                        label: item.name.isEmpty ? "（空键）" : item.name,
                                        value: item.value,
                                        placeholder: "（空）"
                                    )
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(CardBackground())
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            } else if errorMessage == nil {
                ContentUnavailableView(
                    "输入 URL 后自动解析",
                    systemImage: "link",
                    description: Text("拆解协议 / 主机 / 端口 / 路径 / 查询参数")
                )
            }

            Spacer(minLength: 0)
        }
        .onAppear { parse() }
    }

    /// 解析；输入尚未形成完整 URL 前缀时不急着报错
    private func parse() {
        let trimmed = input.trimmed
        guard !trimmed.isEmpty else {
            parsed = nil
            errorMessage = nil
            return
        }
        guard let schemeRange = trimmed.range(of: "://"),
              schemeRange.upperBound < trimmed.endIndex else {
            parsed = nil
            errorMessage = nil
            return
        }
        do {
            parsed = try UrlParser.parse(trimmed)
            errorMessage = nil
        } catch {
            parsed = nil
            errorMessage = error.localizedDescription
        }
    }
}
