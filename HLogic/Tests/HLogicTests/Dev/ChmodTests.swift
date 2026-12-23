//
//  ChmodTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/8/26.
//

import XCTest
@testable import HLogic

/// CHMOD 权限计算逻辑测试
final class ChmodTests: XCTestCase {
    /// 数字 → 符号：755
    func testNumericToSymbolic() throws {
        let result = try ChmodCalculator.toSymbolic(755)
        XCTAssertEqual(result, "rwxr-xr-x")
    }

    /// 符号 → 数字：rwxr-xr-x
    func testSymbolicToNumeric() throws {
        let result = try ChmodCalculator.toNumeric("rwxr-xr-x")
        XCTAssertEqual(result, 755)
    }

    /// 边界：000 / 777
    func testBoundaries() throws {
        XCTAssertEqual(try ChmodCalculator.toSymbolic(0), "---------")
        XCTAssertEqual(try ChmodCalculator.toSymbolic(777), "rwxrwxrwx")
        XCTAssertEqual(try ChmodCalculator.toNumeric("---------"), 0)
    }

    /// 非法输入抛错
    func testInvalidInput() throws {
        XCTAssertThrowsError(try ChmodCalculator.toSymbolic(888))
        XCTAssertThrowsError(try ChmodCalculator.toSymbolic(-1))
        XCTAssertThrowsError(try ChmodCalculator.toNumeric("rwxrwxr"))
        XCTAssertThrowsError(try ChmodCalculator.toNumeric("abc"))
    }

    /// 往返一致性：数字 → 符号 → 数字
    func testRoundTrip() throws {
        for n in [644, 600, 664, 700, 755, 777] {
            let sym = try ChmodCalculator.toSymbolic(n)
            XCTAssertEqual(try ChmodCalculator.toNumeric(sym), n, "n=\(n)")
        }
    }

    /// 单组解析：owner 位（040 的 r 在第 4 位，004 的 r 在第 7 位）
    func testSingleGroup() throws {
        XCTAssertEqual(try ChmodCalculator.toSymbolic(400), "r--------")
        XCTAssertEqual(try ChmodCalculator.toSymbolic(040), "---r-----")
        XCTAssertEqual(try ChmodCalculator.toSymbolic(004), "------r--")
    }

    /// 十进制范围合法但含非八进制位（8/9）必须拒绝
    func testInvalidOctalDigitsThrow() throws {
        XCTAssertThrowsError(try ChmodCalculator.toSymbolic(78))
        XCTAssertThrowsError(try ChmodCalculator.toSymbolic(189))
        XCTAssertThrowsError(try ChmodCalculator.toSymbolic(299))
    }
}
