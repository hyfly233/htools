//
//  QRCodeGeneratorTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/5/26.
//

import XCTest
@testable import HLogic

/// 二维码生成逻辑测试（CoreImage）
final class QRCodeGeneratorTests: XCTestCase {
    /// 生成成功且返回有效 PNG 数据
    func testGeneratePNG() throws {
        let data = try QRCodeGenerator.generatePNG(text: "https://example.com", size: 256)
        XCTAssertGreaterThan(data.count, 100)
        // PNG 魔数校验
        XCTAssertEqual(Array(data.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    }

    /// 空文本抛错
    func testEmptyTextThrows() throws {
        XCTAssertThrowsError(try QRCodeGenerator.generatePNG(text: "", size: 256))
    }

    /// 非法尺寸抛错
    func testInvalidSizeThrows() throws {
        XCTAssertThrowsError(try QRCodeGenerator.generatePNG(text: "abc", size: 0))
        XCTAssertThrowsError(try QRCodeGenerator.generatePNG(text: "abc", size: -10))
    }

    /// 不同纠错级别均生成成功
    func testAllErrorCorrectionLevels() throws {
        for level in QRCodeGenerator.ErrorCorrection.allCases {
            let data = try QRCodeGenerator.generatePNG(text: "level-test", size: 128, errorCorrection: level)
            XCTAssertGreaterThan(data.count, 100, "level=\(level.rawValue)")
        }
    }

    /// 超出纠错级别字节容量时抛出明确错误，而不是返回空白图
    func testOversizedPayloadThrows() throws {
        let limits: [(QRCodeGenerator.ErrorCorrection, Int)] = [
            (.low, 2_953), (.medium, 2_331), (.quartile, 1_663), (.high, 1_273),
        ]
        for (level, capacity) in limits {
            let text = String(repeating: "a", count: capacity + 1)
            XCTAssertThrowsError(try QRCodeGenerator.generatePNG(text: text, size: 128, errorCorrection: level)) { error in
                guard case QRCodeGenerator.GenerateError.contentTooLong(let maxBytes) = error else {
                    return XCTFail("期望 contentTooLong，实际 \(error)")
                }
                XCTAssertEqual(maxBytes, capacity)
            }
        }
    }
}
