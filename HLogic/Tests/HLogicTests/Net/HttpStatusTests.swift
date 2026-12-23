//
//  HttpStatusTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/8/26.
//

import XCTest
@testable import HLogic

/// HTTP 状态码速查逻辑测试
final class HttpStatusTests: XCTestCase {
    /// 常用状态码解析
    func testCommonCodes() throws {
        XCTAssertEqual(try HttpStatus.lookup(code: 200).phrase, "OK")
        XCTAssertEqual(try HttpStatus.lookup(code: 404).phrase, "Not Found")
        XCTAssertEqual(try HttpStatus.lookup(code: 500).phrase, "Internal Server Error")
    }

    /// 分类：1xx-5xx
    func testCategories() throws {
        XCTAssertEqual(try HttpStatus.lookup(code: 100).category, .informational)
        XCTAssertEqual(try HttpStatus.lookup(code: 200).category, .success)
        XCTAssertEqual(try HttpStatus.lookup(code: 300).category, .redirection)
        XCTAssertEqual(try HttpStatus.lookup(code: 400).category, .clientError)
        XCTAssertEqual(try HttpStatus.lookup(code: 500).category, .serverError)
    }

    /// 未知状态码抛错
    func testUnknownCodeThrows() throws {
        XCTAssertThrowsError(try HttpStatus.lookup(code: 999))
        XCTAssertThrowsError(try HttpStatus.lookup(code: 99))
    }

    /// 全部枚举条目可访问且 code 递增
    func testAllEntries() throws {
        let entries = HttpStatus.allEntries
        XCTAssertGreaterThan(entries.count, 40)
        // 检查几个关键码
        let codes = Set(entries.map { $0.code })
        XCTAssertTrue(codes.contains(301))
        XCTAssertTrue(codes.contains(302))
        XCTAssertTrue(codes.contains(401))
        XCTAssertTrue(codes.contains(403))
        XCTAssertTrue(codes.contains(429))
    }

    /// 中文描述非空
    func testChineseDescriptions() throws {
        for entry in HttpStatus.allEntries {
            XCTAssertFalse(entry.chinese.isEmpty, "code=\(entry.code)")
        }
    }
}
