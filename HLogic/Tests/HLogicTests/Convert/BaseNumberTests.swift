//
//  BaseNumberTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 数字进制转换逻辑测试
final class BaseNumberTests: XCTestCase {
    /// 十进制 → 各进制
    func testFromDecimal() throws {
        XCTAssertEqual(BaseNumber.convert("255", from: 10, to: 16), "FF")
        XCTAssertEqual(BaseNumber.convert("255", from: 10, to: 2), "11111111")
        XCTAssertEqual(BaseNumber.convert("255", from: 10, to: 8), "377")
    }

    /// 各进制 → 十进制
    func testToDecimal() throws {
        XCTAssertEqual(BaseNumber.convert("FF", from: 16, to: 10), "255")
        XCTAssertEqual(BaseNumber.convert("11111111", from: 2, to: 10), "255")
        XCTAssertEqual(BaseNumber.convert("377", from: 8, to: 10), "255")
    }

    /// 大小写十六进制输入
    func testHexCaseInsensitive() throws {
        XCTAssertEqual(BaseNumber.convert("ff", from: 16, to: 10), "255")
    }

    /// 非法数字字符返回 nil
    func testInvalidDigit() throws {
        XCTAssertNil(BaseNumber.convert("12G", from: 16, to: 10))
        XCTAssertNil(BaseNumber.convert("102", from: 2, to: 10))
    }

    /// 空输入返回 nil
    func testEmpty() throws {
        XCTAssertNil(BaseNumber.convert("", from: 10, to: 16))
    }

    /// 0 值边界
    func testZero() throws {
        XCTAssertEqual(BaseNumber.convert("0", from: 10, to: 2), "0")
    }

    /// 非 ASCII 全案展开字符（如 ﬀ → FF）不能当合法十六进制
    func testUnicodeCaseFoldRejected() throws {
        XCTAssertNil(BaseNumber.convert("ﬀ", from: 16, to: 10))
    }

    /// 支持 2...16 任意进制
    func testArbitraryBaseWithinRange() throws {
        XCTAssertEqual(BaseNumber.convert("120", from: 3, to: 10), "15")
    }
}
