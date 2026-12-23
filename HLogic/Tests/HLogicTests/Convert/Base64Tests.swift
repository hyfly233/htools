//
//  Base64Tests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// Base64 编解码逻辑测试
final class Base64Tests: XCTestCase {
    /// 标准 Base64 往返一致性（含中文）
    func testBase64RoundTrip() throws {
        let input = "Hello, 工具箱!"
        XCTAssertEqual(Base64.encode(input), "SGVsbG8sIOW3peWFt+eusSE=")
        XCTAssertEqual(Base64.decode("SGVsbG8sIOW3peWFt+eusSE="), input)
    }

    /// URL 安全模式：+ / = 替换为 - _ 且去填充
    func testBase64URLSafe() throws {
        XCTAssertEqual(Base64.encodeURLSafe("?/+"), "Py8r")
        XCTAssertEqual(Base64.decodeURLSafe("Py8r"), "?/+")
    }

    /// 空字符串边界
    func testBase64Empty() throws {
        XCTAssertEqual(Base64.encode(""), "")
        XCTAssertEqual(Base64.decode(""), "")
    }

    /// 非法输入返回 nil（不崩溃）
    func testBase64InvalidInputReturnsNil() throws {
        XCTAssertNil(Base64.decode("!!!not-base64!!!"))
    }

    /// URL 安全解码兼容标准输入（无填充）
    func testBase64DecodeURLSafeWithoutPadding() throws {
        XCTAssertEqual(Base64.decodeURLSafe("SGVsbG8sIOW3peWFt-eusSE"), "Hello, 工具箱!")
    }

    /// 换行/空白包裹的 Base64 可解码
    func testWhitespaceInBase64Accepted() throws {
        XCTAssertEqual(Base64.decode("SGVs\nbG8=\n"), "Hello")
        XCTAssertEqual(Base64.decodeURLSafe("SGVs\n bG8"), "Hello")
    }
}
