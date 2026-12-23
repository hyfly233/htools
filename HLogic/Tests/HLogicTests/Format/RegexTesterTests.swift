//
//  RegexTesterTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 正则测试器逻辑测试
final class RegexTesterTests: XCTestCase {
    /// 基础匹配：返回所有匹配文本与范围
    func testFindMatches() throws {
        let matches = try RegexTester.findMatches(pattern: #"\d+"#, in: "a1 b22 c333")
        XCTAssertEqual(matches.count, 3)
        XCTAssertEqual(matches[0].text, "1")
        XCTAssertEqual(matches[1].text, "22")
        XCTAssertEqual(matches[2].text, "333")
    }

    /// 捕获组提取
    func testCaptureGroups() throws {
        let matches = try RegexTester.findMatches(pattern: #"(\w+)@(\w+)"#, in: "user@host")
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches[0].groups, ["user", "host"])
    }

    /// 无匹配返回空数组
    func testNoMatch() throws {
        let matches = try RegexTester.findMatches(pattern: #"\d+"#, in: "abc")
        XCTAssertTrue(matches.isEmpty)
    }

    /// 非法正则抛出错误
    func testInvalidPatternThrows() throws {
        XCTAssertThrowsError(try RegexTester.findMatches(pattern: "([", in: "abc"))
    }

    /// 大小写不敏感 flag
    func testCaseInsensitive() throws {
        let matches = try RegexTester.findMatches(pattern: "abc", in: "ABC", caseInsensitive: true)
        XCTAssertEqual(matches.count, 1)
    }

    /// 中文文本不崩溃（回归：NSRange 长度必须用 UTF-16 而非 UTF-8 字节数）
    func testChineseTextDoesNotCrash() throws {
        let matches = try RegexTester.findMatches(pattern: #"\d+"#, in: "订单号：1001 和 2002，共 2 单")
        XCTAssertEqual(matches.count, 3)
        XCTAssertEqual(matches.map(\.text), ["1001", "2002", "2"])
    }

    /// 中文 + emoji 混合不崩溃（emoji 在 UTF-16 是代理对，最易越界）
    func testEmojiMixedTextDoesNotCrash() throws {
        let matches = try RegexTester.findMatches(pattern: #"[\w]+"#, in: "订单🚀1001号")
        XCTAssertFalse(matches.isEmpty)
    }

    /// 捕获组在中文文本中的位置正确（UTF-16 索引对齐）
    func testCaptureGroupsWithChinese() throws {
        let matches = try RegexTester.findMatches(pattern: #"用户[：:]([\u4e00-\u9fa5]+)"#, in: "欢迎 用户：小明 光临")
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches[0].groups, ["小明"])
    }

    /// truncated 标记与 maxMatches <= 0 行为
    func testSearchTruncatedFlagAndZeroLimit() throws {
        let result = try RegexTester.search(pattern: "a", in: "aaaaa", maxMatches: 3)
        XCTAssertEqual(result.matches.count, 3)
        XCTAssertTrue(result.truncated)
        let exact = try RegexTester.search(pattern: "a", in: "aaa", maxMatches: 3)
        XCTAssertEqual(exact.matches.count, 3)
        XCTAssertFalse(exact.truncated)
        let zero = try RegexTester.search(pattern: "a", in: "aaa", maxMatches: 0)
        XCTAssertTrue(zero.matches.isEmpty)
        XCTAssertFalse(zero.truncated)
    }

    /// 取消回调可提前停止枚举
    func testSearchCancellationCallback() throws {
        var checks = 0
        let result = try RegexTester.search(pattern: "a", in: "aaaaa", shouldCancel: {
            checks += 1
            return checks > 1
        })
        XCTAssertTrue(result.matches.count < 5)
        XCTAssertTrue(result.cancelled)
    }

    /// 超长模式/输入返回明确错误
    func testSizeLimits() throws {
        let longPattern = String(repeating: "a", count: RegexTester.maxPatternLength + 1)
        XCTAssertThrowsError(try RegexTester.search(pattern: longPattern, in: "a"))
        let longInput = String(repeating: "a", count: RegexTester.maxInputLength + 1)
        XCTAssertThrowsError(try RegexTester.search(pattern: "a", in: longInput))
    }

    /// 过多捕获组受预算限制并标记 truncated
    func testCaptureGroupBudget() throws {
        let pattern = String(repeating: "(a)", count: 105)
        let result = try RegexTester.search(pattern: pattern, in: String(repeating: "a", count: 105))
        XCTAssertEqual(result.matches.first?.groups.count, RegexTester.maxCaptureGroupsPerMatch)
        XCTAssertTrue(result.truncated)
    }
}
