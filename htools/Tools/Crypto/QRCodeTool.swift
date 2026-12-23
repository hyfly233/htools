//
//  QRCodeTool.swift
//  htools
//
//  Created by fly hy on 8/5/26.
//

import SwiftUI
import HLogic

// MARK: - 二维码生成工具

/// 二维码生成：文本/URL → PNG 二维码，尺寸与纠错级别可选
struct QRCodeTool: View {
    @State private var model = QRCodeToolModel()
    @Environment(\.displayScale) private var displayScale

    /// 像素尺寸按当前窗口可观察的显示缩放换算为 point，切换屏幕时自动刷新
    private var displaySide: CGFloat {
        CGFloat(model.renderedSize) / max(1, displayScale)
    }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            // 输入区
            InputTextEditor(text: $model.input, placeholder: "输入文本 / URL…", isPrimaryInput: true)
                .frame(height: 90)
                .onChange(of: model.input) { _, _ in model.scheduleRegenerate() }

            // 控制区
            HStack {
                Text("尺寸")
                    .foregroundStyle(.secondary)
                Slider(value: $model.size, in: 128...512, step: 32)
                    .frame(width: 180)
                    .onChange(of: model.size) { _, _ in model.scheduleRegenerate() }
                Text("\(model.renderedSize) px")
                    .font(.caption.monospaced())
                    .frame(width: 56, alignment: .leading)

                Text("纠错")
                    .foregroundStyle(.secondary)
                Picker("纠错", selection: $model.correction) {
                    ForEach(QRCodeGenerator.ErrorCorrection.allCases, id: \.self) { level in
                        Text(model.levelName(level)).tag(level)
                    }
                }
                .labelsHidden()
                .frame(width: 90)
                .onChange(of: model.correction) { _, _ in model.scheduleRegenerate() }

                Spacer()

                Button {
                    if let pngData = model.pngData {
                        if copyDataToPasteboard(pngData) {
                            model.copyMessage = nil
                        } else {
                            model.copyMessage = "复制失败：无法写入剪贴板"
                        }
                    }
                } label: {
                    Label("复制 PNG", systemImage: "doc.on.doc")
                }
                .disabled(model.pngData == nil || model.isGenerating)
            }

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if let copyMessage = model.copyMessage {
                Text(copyMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            // 二维码展示
            ZStack {
                if let image = model.image {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: displaySide, height: displaySide)
                        .opacity(model.isGenerating ? 0.4 : 1)
                } else if model.errorMessage == nil {
                    ContentUnavailableView(
                        "输入内容后生成二维码",
                        systemImage: "qrcode"
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if model.isGenerating {
                    ProgressView()
                }
            }

            Spacer()
        }
        .onAppear { model.scheduleRegenerate() }
        .onDisappear { model.cancel() }
    }
}

// MARK: - 工具状态与计算

private struct QRRequest: Sendable {
    let text: String
    let size: Int
    let correction: QRCodeGenerator.ErrorCorrection
}

private struct QRResponse: Sendable {
    let data: Data?
    let pixels: Int
    let error: String?
}

/// 二维码工具状态：@Observable 引用类型，允许后台任务回写（M4）
@MainActor
@Observable
final class QRCodeToolModel {
    var input = "https://example.com"
    var size: Double = 256
    var correction = QRCodeGenerator.ErrorCorrection.medium
    private(set) var image: NSImage?
    private(set) var pngData: Data?
    private(set) var renderedSize = 256
    private(set) var errorMessage: String?
    private(set) var isGenerating = false
    var copyMessage: String?

    private var computeTask: Task<Void, Never>?
    private var computeGeneration = 0

    @ObservationIgnored
    private lazy var worker = LatestWorker<QRRequest, QRResponse> { request, isCancelled in
        guard !isCancelled() else { return QRResponse(data: nil, pixels: 0, error: nil) }
        do {
            let data = try QRCodeGenerator.generatePNG(
                text: request.text,
                size: request.size,
                errorCorrection: request.correction
            )
            guard !isCancelled() else { return QRResponse(data: nil, pixels: 0, error: nil) }
            return QRResponse(data: data, pixels: QRCodeToolModel.pngPixelWidth(data) ?? request.size, error: nil)
        } catch {
            return QRResponse(data: nil, pixels: 0, error: error.localizedDescription)
        }
    }

    func levelName(_ level: QRCodeGenerator.ErrorCorrection) -> String {
        switch level {
        case .low: "L"
        case .medium: "M"
        case .quartile: "Q"
        case .high: "H"
        }
    }

    func scheduleRegenerate() {
        computeGeneration &+= 1
        let generation = computeGeneration
        computeTask?.cancel()
        worker.cancel()
        isGenerating = true
        let requestedSize = Int(size)
        guard !input.trimmed.isEmpty else {
            // 清空输入时立即清除旧二维码，避免复制到过期内容
            image = nil
            pngData = nil
            errorMessage = nil
            copyMessage = nil
            renderedSize = requestedSize
            isGenerating = false
            return
        }
        errorMessage = nil
        copyMessage = nil
        computeTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            regenerate(generation: generation, requestedSize: requestedSize)
        }
    }

    func cancel() {
        computeGeneration &+= 1
        computeTask?.cancel()
        worker.cancel()
        isGenerating = false
    }

    private func regenerate(generation: Int, requestedSize: Int) {
        guard generation == computeGeneration else { return }
        let text = input
        guard !text.trimmed.isEmpty else {
            image = nil
            pngData = nil
            errorMessage = nil
            copyMessage = nil
            renderedSize = requestedSize
            isGenerating = false
            return
        }
        worker.submit(QRRequest(text: text, size: requestedSize, correction: correction)) { [weak self] response in
            guard let self, self.computeGeneration == generation else { return }
            defer { self.isGenerating = false }
            guard let data = response.data else {
                self.image = nil
                self.pngData = nil
                self.renderedSize = requestedSize
                self.errorMessage = response.error
                self.copyMessage = nil
                return
            }
            guard let decoded = NSImage(data: data) else {
                self.image = nil
                self.pngData = nil
                self.renderedSize = requestedSize
                self.errorMessage = "二维码图像解码失败"
                self.copyMessage = nil
                return
            }
            self.image = decoded
            self.pngData = data
            self.renderedSize = response.pixels
            self.errorMessage = nil
            self.copyMessage = nil
        }
    }

    /// 从 PNG IHDR 块读取像素宽度
    nonisolated private static func pngPixelWidth(_ data: Data) -> Int? {
        let header = [UInt8](data.prefix(24))
        guard header.count >= 24,
              Array(header[12..<16]) == [0x49, 0x48, 0x44, 0x52] else {
            return nil
        }
        var width: UInt32 = 0
        for index in 16..<20 {
            width = (width << 8) | UInt32(header[index])
        }
        return Int(width)
    }
}
