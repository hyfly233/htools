//
//  PercentageTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/8/26.
//

import XCTest
@testable import HLogic

/// 百分比计算器逻辑测试
final class PercentageTests: XCTestCase {
    /// 已知部分/整体求百分比
    func testPercentOf() throws {
        let result = try Percentage.calculate(part: 25, whole: 200)
        XCTAssertEqual(result, 12.5, accuracy: 1e-9)
    }

    /// 整体为 0 抛错
    func testZeroWholeThrows() throws {
        XCTAssertThrowsError(try Percentage.calculate(part: 10, whole: 0))
    }

    /// 百分比求部分值
    func testPartFromPercent() throws {
        let part = try Percentage.part(percent: 20, of: 50)
        XCTAssertEqual(part, 10, accuracy: 1e-9)
    }

    /// 整体求值：部分 / 百分比
    func testWholeFromPart() throws {
        let whole = try Percentage.whole(part: 25, percent: 12.5)
        XCTAssertEqual(whole, 200, accuracy: 1e-9)
    }

    /// 变化率：(新-旧)/旧 × 100
    func testChangeRate() throws {
        let rate = try Percentage.change(from: 80, to: 100)
        XCTAssertEqual(rate, 25, accuracy: 1e-9)
        let decrease = try Percentage.change(from: 100, to: 80)
        XCTAssertEqual(decrease, -20, accuracy: 1e-9)
    }

    /// 旧值为 0 抛错
    func testZeroOldThrows() throws {
        XCTAssertThrowsError(try Percentage.change(from: 0, to: 10))
    }

    /// 非有限输入/结果必须抛错
    func testNonFiniteRejected() throws {
        XCTAssertThrowsError(try Percentage.calculate(part: .nan, whole: 10))
        XCTAssertThrowsError(try Percentage.part(percent: .infinity, of: 10))
        XCTAssertThrowsError(try Percentage.whole(part: 10, percent: .nan))
        XCTAssertThrowsError(try Percentage.change(from: 10, to: .infinity))
    }

    /// 极端异号大数相减溢出不误报 nonFinite
    func testChangeRateOverflowFallback() throws {
        let rate = try Percentage.change(from: 1e308, to: -1e308)
        XCTAssertEqual(rate, -200, accuracy: 1e-6)
    }

    /// part 先除 100 缩放避免中间乘法溢出
    func testPartIntermediateOverflowAvoided() throws {
        let value = try Percentage.part(percent: 1e155, of: 1e155)
        XCTAssertTrue(value.isFinite)
        XCTAssertEqual(value, 1e308, accuracy: 1e292)
    }
}
