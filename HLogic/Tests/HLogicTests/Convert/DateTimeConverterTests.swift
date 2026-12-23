//
//  DateTimeConverterTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 日期时间转换逻辑测试
final class DateTimeConverterTests: XCTestCase {
    /// Unix 时间戳 → 可读格式（UTC）
    func testTimestampToFormatted() throws {
        let result = try DateTimeConverter.format(timestamp: 1_752_710_400, timeZone: "UTC")
        // 2025-07-17 00:00:00 UTC
        XCTAssertEqual(result, "2025-07-17 00:00:00")
    }

    /// 可读格式 → Unix 时间戳（UTC）
    func testFormattedToTimestamp() throws {
        let timestamp = try DateTimeConverter.timestamp(from: "2025-07-17 00:00:00", timeZone: "UTC")
        XCTAssertEqual(timestamp, 1_752_710_400)
    }

    /// 时区偏移：北京 +08:00
    func testTimeZoneShift() throws {
        let result = try DateTimeConverter.format(timestamp: 1_752_710_400, timeZone: "Asia/Shanghai")
        XCTAssertEqual(result, "2025-07-17 08:00:00")
    }

    /// 非法时间戳抛出错误
    func testInvalidTimestamp() throws {
        XCTAssertThrowsError(try DateTimeConverter.format(timestamp: -999_999_999_999_999, timeZone: "UTC"))
    }

    /// 非法时间字符串抛出错误
    func testInvalidDateString() throws {
        XCTAssertThrowsError(try DateTimeConverter.timestamp(from: "not a date", timeZone: "UTC"))
    }

    /// 时区别名大小写不敏感
    func testTimeZoneAliasCaseInsensitive() throws {
        XCTAssertEqual(try DateTimeConverter.format(timestamp: 1_752_710_400, timeZone: "Gmt"), "2025-07-17 00:00:00")
        XCTAssertNoThrow(try DateTimeConverter.format(timestamp: 1_752_710_400, timeZone: "Utc"))
    }

    /// 反向解析同样拒绝超出范围日期
    func testTimestampFromDateRangeGuarded() throws {
        XCTAssertThrowsError(try DateTimeConverter.timestamp(from: "9999-12-31 23:59:59", timeZone: "UTC"))
    }

    /// 尾随多余数字不满足严格格式
    func testStrictDateStringRejectsTrailingDigits() throws {
        XCTAssertThrowsError(try DateTimeConverter.timestamp(from: "2025-07-17 00:00:009", timeZone: "UTC"))
        XCTAssertThrowsError(try DateTimeConverter.timestamp(from: "2025-07-17 00:00:00abc", timeZone: "UTC"))
    }
}
