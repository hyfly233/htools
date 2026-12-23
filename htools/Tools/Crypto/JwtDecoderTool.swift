//
//  JwtDecoderTool.swift
//  htools
//
//  Created by fly hy on 8/5/26.
//

import SwiftUI
import HLogic

// MARK: - JWT 解码工具

/// JWT 解码：header / payload 键值展示 + 签名原文 + 过期提示
struct JwtDecoderTool: View {
    @State private var model = JwtDecoderToolModel()

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            InputTextEditor(text: $model.input, placeholder: "粘贴 JWT（header.payload.signature）…", isPrimaryInput: true)
                .frame(height: 120)
                .onChange(of: model.input) { _, _ in model.scheduleCompute() }

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if model.hasResult {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // 基本信息
                        VStack(alignment: .leading, spacing: 6) {
                            CopyableValueRow(label: "算法", value: model.algorithm ?? "（未知）", maxDisplayCharacters: 200)
                            if let exp = model.expirationTimestamp {
                                CopyableValueRow(label: "过期时间", value: JwtDecoderToolModel.formatTimestamp(exp))
                                TimelineView(.periodic(from: Date(), by: 1)) { context in
                                    CopyableValueRow(
                                        label: "状态",
                                        value: exp <= context.date.timeIntervalSince1970 ? "已过期" : "未过期"
                                    )
                                }
                            } else {
                                CopyableValueRow(label: "过期时间", value: "（未设置 exp）")
                            }
                            if let iat = model.issuedAtTimestamp {
                                CopyableValueRow(label: "签发时间", value: JwtDecoderToolModel.formatTimestamp(iat))
                            }
                        }
                        .padding(10)
                        .background(CardBackground())

                        // Header / Payload JSON（展示与复制共用同一份文本）
                        JsonSection(title: "Header", pretty: model.prettyHeader)
                        JsonSection(title: "Payload", pretty: model.prettyPayload)

                        // 签名
                        OutputSection(
                            text: model.signature,
                            label: "签名（base64url）",
                            emptyHint: "（无签名）",
                            isPrimaryOutput: true
                        )
                        .frame(height: 60)
                    }
                }
                .frame(maxHeight: .infinity)
            } else if model.errorMessage == nil {
                ContentUnavailableView(
                    "粘贴 JWT 后自动解析",
                    systemImage: "key.horizontal",
                    description: Text("支持标准三段式 JWT，仅解码不验签")
                )
            }

            Spacer(minLength: 0)
        }
        .onAppear { model.scheduleCompute() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct JwtRequest: Sendable {
    let rawText: String
}

private struct JwtResult: Sendable {
    let outcome: JwtDecoderToolModel.Outcome?
    let error: String?
}

/// JWT 工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class JwtDecoderToolModel {
    struct Outcome: Sendable {
        let algorithm: String?
        let expirationTimestamp: TimeInterval?
        let issuedAtTimestamp: TimeInterval?
        let signature: String
        let prettyHeader: String
        let prettyPayload: String
    }

    /// 单次接受的最大输入字节数
    nonisolated static let maxInputBytes = 512 * 1024

    var input = ""
    private(set) var hasResult = false
    private(set) var algorithm: String?
    private(set) var expirationTimestamp: TimeInterval?
    private(set) var issuedAtTimestamp: TimeInterval?
    private(set) var signature = ""
    private(set) var prettyHeader = ""
    private(set) var prettyPayload = ""
    private(set) var errorMessage: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<JwtRequest, JwtResult> { request, isCancelled in
        guard !isCancelled() else { return JwtResult(outcome: nil, error: nil) }
        let (outcome, error) = JwtDecoderToolModel.compute(request.rawText)
        return JwtResult(outcome: outcome, error: error)
    }

    func scheduleCompute() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        clearResult()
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

    private func clearResult() {
        hasResult = false
        algorithm = nil
        expirationTimestamp = nil
        issuedAtTimestamp = nil
        signature = ""
        prettyHeader = ""
        prettyPayload = ""
    }

    private func compute(generation: Int) {
        let raw = input
        guard !raw.isEmpty else {
            clearResult()
            errorMessage = nil
            return
        }
        // 全部校验/trim/解码/序列化都在后台执行，避免在主线程扫描大输入或 trim
        worker.submit(JwtRequest(rawText: raw)) { [weak self] result in
            guard let self, self.computeGeneration == generation else { return }
            if let outcome = result.outcome {
                self.apply(outcome)
                self.errorMessage = nil
            } else {
                self.clearResult()
                self.errorMessage = result.error
            }
        }
    }

    private func apply(_ outcome: Outcome) {
        hasResult = true
        algorithm = outcome.algorithm
        expirationTimestamp = outcome.expirationTimestamp
        issuedAtTimestamp = outcome.issuedAtTimestamp
        signature = outcome.signature
        prettyHeader = outcome.prettyHeader
        prettyPayload = outcome.prettyPayload
    }

    nonisolated private static func compute(_ rawText: String) -> (Outcome?, String?) {
        guard rawText.utf8.count <= maxInputBytes else {
            return (nil, "JWT 输入过长（最多 \(maxInputBytes) 字节）")
        }
        let text = rawText.trimmed
        guard !text.isEmpty else { return (nil, nil) }
        do {
            let decoded = try JwtDecoder.decode(text)
            guard let headerJSON = prettyJSON(decoded.header),
                  let payloadJSON = prettyJSON(decoded.payload) else {
                return (nil, "Header / Payload 序列化失败")
            }
            return (
                Outcome(
                    algorithm: decoded.algorithm,
                    expirationTimestamp: decoded.expirationTimestamp,
                    issuedAtTimestamp: decoded.issuedAtTimestamp,
                    signature: decoded.signature,
                    prettyHeader: headerJSON,
                    prettyPayload: payloadJSON
                ),
                nil
            )
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    /// 字典 → 格式化 JSON；失败返回 nil 由调用方报错
    nonisolated private static func prettyJSON(_ dict: [String: Any]) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    /// 时间戳 → 可读时间（本地时区）
    nonisolated static func formatTimestamp(_ ts: TimeInterval) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: ts))
    }
}

// MARK: - JSON 展示区

/// 字典 → 格式化 JSON 展示（超长时限制渲染，复制仍完整）
private struct JsonSection: View {
    let title: String
    let pretty: String
    @State private var copyFailed = false

    private static let maxRenderedCharacters = 30_000

    private var renderedText: String {
        let prefix = pretty.prefix(Self.maxRenderedCharacters)
        guard prefix.endIndex != pretty.endIndex else { return pretty }
        return String(prefix) + "\n…（内容较长，仅显示前 \(Self.maxRenderedCharacters) 个字符；复制按钮仍复制完整内容）"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if copyFailed {
                    Text("复制失败：无法写入剪贴板")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if !pretty.isEmpty {
                    Button {
                        copyFailed = !copyToPasteboard(pretty)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                    }
                    .controlSize(.small)
                    .accessibilityLabel("复制 \(title)")
                }
            }
            .onChange(of: pretty) { _, _ in copyFailed = false }
            Text(renderedText)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(CardBackground())
        }
    }
}
