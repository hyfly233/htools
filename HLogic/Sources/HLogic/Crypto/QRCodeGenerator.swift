//
//  QRCodeGenerator.swift
//  HLogic
//
//  Created by fly hy on 8/5/26.
//

import Foundation
import CoreImage

// MARK: - 二维码生成

/// 二维码生成：CoreImage CIQRCodeGenerator → PNG Data（零第三方依赖）
public enum QRCodeGenerator {
    /// 输出尺寸上限（避免超大位图耗尽内存）
    private static let maxSize = 4_096
    /// 共享软件渲染上下文（CIContext 线程安全）
    private static let context = CIContext(options: [.useSoftwareRenderer: true])

    /// 纠错级别
    public enum ErrorCorrection: String, CaseIterable, Sendable {
        /// 约 7% 容错
        case low = "L"
        /// 约 15% 容错
        case medium = "M"
        /// 约 25% 容错
        case quartile = "Q"
        /// 约 30% 容错
        case high = "H"
    }

    /// 生成错误
    public enum GenerateError: LocalizedError {
        case emptyText
        case invalidSize
        case contentTooLong(Int)
        case filterFailed

        public var errorDescription: String? {
            switch self {
            case .emptyText:
                return "二维码内容不能为空"
            case .invalidSize:
                return "二维码尺寸必须在 1...4096 之间"
            case .contentTooLong(let capacity):
                return "二维码内容过长（当前纠错级别最多 \(capacity) 字节）"
            case .filterFailed:
                return "二维码生成失败"
            }
        }
    }

    /// 各纠错级别的 UTF-8 字节容量上限（QR byte mode，对应版本 40）
    private static func maxByteCapacity(for level: ErrorCorrection) -> Int {
        switch level {
        case .low: 2_953
        case .medium: 2_331
        case .quartile: 1_663
        case .high: 1_273
        }
    }

    /// 生成二维码 PNG 数据
    ///
    /// - Parameters:
    ///   - text: 编码内容（URL / 文本 / WIFI 配置等），原样保留首尾空白
    ///   - size: 输出边长目标（像素，1...4096；实际按整数模块倍数取最接近值）
    ///   - errorCorrection: 纠错级别，默认 medium
    public static func generatePNG(text: String, size: Int, errorCorrection: ErrorCorrection = .medium) throws -> Data {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw GenerateError.emptyText }
        guard size > 0, size <= maxSize else { throw GenerateError.invalidSize }
        let payload = Data(text.utf8)
        let capacity = Self.maxByteCapacity(for: errorCorrection)
        guard payload.count <= capacity else { throw GenerateError.contentTooLong(capacity) }

        guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
            throw GenerateError.filterFailed
        }
        filter.setValue(payload, forKey: "inputMessage")
        filter.setValue(errorCorrection.rawValue, forKey: "inputCorrectionLevel")

        guard let outputImage = filter.outputImage else {
            throw GenerateError.filterFailed
        }
        let extent = outputImage.extent
        let maxSide = max(extent.width, extent.height)
        guard extent.width.isFinite, extent.height.isFinite,
              extent.width >= 1, extent.height >= 1,
              maxSide.isFinite, maxSide <= CGFloat(maxSize) else {
            throw GenerateError.filterFailed
        }

        // QR 规范要求四周至少 4 个模块的静区；先按最近邻设置采样再整数倍放大
        let quietModules = 4
        let rawWidth = Int(maxSide.rounded())
        guard rawWidth >= 1 else { throw GenerateError.filterFailed }
        let totalModules = rawWidth + quietModules * 2
        var scale = max(1, Int((CGFloat(size) / CGFloat(totalModules)).rounded()))
        while scale > 1, totalModules * scale > maxSize {
            scale -= 1
        }
        let scaledSide = totalModules * scale
        let normalized = outputImage
            .samplingNearest()
            .transformed(by: CGAffineTransform(translationX: -outputImage.extent.minX, y: -outputImage.extent.minY))
        let scaled = normalized.transformed(by: CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale)))
        let offset = CGFloat(quietModules * scale)
        let positioned = scaled.transformed(by: CGAffineTransform(translationX: offset, y: offset))
        let background = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1))
            .cropped(to: CGRect(x: 0, y: 0, width: scaledSide, height: scaledSide))
        let composed = positioned.composited(over: background)

        guard let pngData = context.pngRepresentation(
            of: composed,
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        ) else {
            throw GenerateError.filterFailed
        }
        return pngData
    }
}
