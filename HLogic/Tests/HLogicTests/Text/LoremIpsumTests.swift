//
//  LoremIpsumTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// Lorem Ipsum 生成器逻辑测试
final class LoremIpsumTests: XCTestCase {
    /// 生成指定段落数，段落以换行分隔
    func testParagraphCount() throws {
        let text = LoremIpsum.generate(paragraphs: 3)
        let paragraphs = text.split(separator: "\n")
        XCTAssertEqual(paragraphs.count, 3)
        XCTAssertFalse(paragraphs[0].isEmpty)
    }

    /// 单段落：以句号结尾
    func testSingleParagraphEndsWithPeriod() throws {
        let text = LoremIpsum.generate(paragraphs: 1)
        XCTAssertTrue(text.hasSuffix("."))
    }

    /// 单词数量在合理范围内
    func testWordCount() throws {
        let text = LoremIpsum.generate(paragraphs: 2)
        let words = text.split(separator: " ")
        XCTAssertGreaterThan(words.count, 10)
        XCTAssertLessThan(words.count, 500)
    }

    /// 每个单词只含字母与常见标点
    func testWordsAreAlphabetic() throws {
        let text = LoremIpsum.generate(paragraphs: 1)
        for word in text.split(separator: " ") {
            let letters = word.filter { $0.isLetter || $0 == "." || $0 == "," }
            XCTAssertFalse(letters.isEmpty, "word=\(word)")
        }
    }
}
