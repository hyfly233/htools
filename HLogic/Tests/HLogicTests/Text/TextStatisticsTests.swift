//
//  TextStatisticsTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 文本统计逻辑测试
final class TextStatisticsTests: XCTestCase {
    /// 基础统计：字符/单词/行/字节
    func testBasicCounts() throws {
        let stats = TextStatistics.analyze("Hello world\nfoo bar baz")
        XCTAssertEqual(stats.characters, 23)          // "Hello world"(11) + 换行(1) + "foo bar baz"(11)
        XCTAssertEqual(stats.words, 5)
        XCTAssertEqual(stats.lines, 2)
        XCTAssertEqual(stats.bytes, 23)               // ASCII
    }

    /// 中文统计：字符数与字节数区分
    func testChineseCounts() throws {
        let stats = TextStatistics.analyze("你好世界")
        XCTAssertEqual(stats.characters, 4)
        XCTAssertEqual(stats.bytes, 12)               // 每字 3 字节 UTF-8
    }

    /// 空白处理：非空白字符统计
    func testNonWhitespace() throws {
        let stats = TextStatistics.analyze("a  b\tc\n d")
        XCTAssertEqual(stats.nonWhitespaceCharacters, 4)
    }

    /// 空文本
    func testEmpty() throws {
        let stats = TextStatistics.analyze("")
        XCTAssertEqual(stats.characters, 0)
        XCTAssertEqual(stats.words, 0)
        XCTAssertEqual(stats.lines, 1)                // 空文本也算 1 行
    }

    /// 最频繁词 Top N
    func testTopWords() throws {
        let stats = TextStatistics.analyze("a b b c c c")
        let top = stats.topWords(limit: 2)
        XCTAssertEqual(top.first?.word, "c")
        XCTAssertEqual(top.first?.count, 3)
        XCTAssertEqual(top.count, 2)
    }

    /// CRLF 行数与数字词统计
    func testCRLFAndNumericTopWords() throws {
        let stats = TextStatistics.analyze("a\r\nb\r\n")
        XCTAssertEqual(stats.lines, 3)
        let numeric = TextStatistics.analyze("123 456 123")
        XCTAssertEqual(numeric.words, 3)
        XCTAssertEqual(numeric.topWords(limit: 1).first?.word, "123")
        XCTAssertEqual(numeric.topWords(limit: 1).first?.count, 2)
    }

    /// 长标点 token 裁剪不崩溃且只保留字母数字内容
    func testPunctuationHeavyToken() throws {
        let stats = TextStatistics.analyze("===Hello!!!")
        XCTAssertEqual(stats.words, 1)
        XCTAssertEqual(stats.topWords(limit: 1).first?.word, "hello")
    }

    /// 取消回调可提前中止分析
    func testAnalyzeCancellation() throws {
        let text = String(repeating: "word ", count: 10_000)
        let stats = TextStatistics.analyze(text, shouldCancel: { true })
        XCTAssertLessThan(stats.characters, text.count)
        XCTAssertTrue(stats.isPartial)
        XCTAssertEqual(stats.bytes, 0)
    }

    /// 超长无空白 token 截断存储且仍计入词数
    func testVeryLongTokenBounded() throws {
        let stats = TextStatistics.analyze(String(repeating: "a", count: 10_000))
        XCTAssertEqual(stats.words, 1)
        XCTAssertTrue(stats.topWords(limit: 1).first?.word.hasSuffix("…") == true)
    }

    /// 大量不同 token 时词频表有上限，避免常驻内存随输入无限增长
    func testDistinctTokenTrackingBounded() throws {
        let text = (0..<(TextStatistics.maxTrackedTokens * 2)).map { "w\($0)" }.joined(separator: " ")
        let stats = TextStatistics.analyze(text)
        XCTAssertEqual(stats.words, TextStatistics.maxTrackedTokens * 2)
        XCTAssertLessThanOrEqual(stats.trackedTokenCount, TextStatistics.maxTrackedTokens)
        XCTAssertLessThanOrEqual(stats.topWords(limit: 5).count, 5)
    }
}
