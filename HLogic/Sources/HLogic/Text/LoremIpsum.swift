//
//  LoremIpsum.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - Lorem Ipsum 生成器

/// Lorem Ipsum 生成器：经典拉丁文占位文本
public enum LoremIpsum {
    /// 词库（经典 Lorem 词汇）
    private static let words = [
        "lorem", "ipsum", "dolor", "sit", "amet", "consectetur", "adipiscing", "elit",
        "sed", "do", "eiusmod", "tempor", "incididunt", "ut", "labore", "et", "dolore",
        "magna", "aliqua", "enim", "ad", "minim", "veniam", "quis", "nostrud",
        "exercitation", "ullamco", "laboris", "nisi", "aliquip", "ex", "ea", "commodo",
        "consequat", "duis", "aute", "irure", "in", "reprehenderit", "voluptate", "velit",
        "esse", "cillum", "fugiat", "nulla", "pariatur", "excepteur", "sint", "occaecat",
        "cupidatat", "non", "proident", "sunt", "culpa", "qui", "officia", "deserunt",
        "mollit", "anim", "id", "est", "laborum",
    ]

    /// 生成指定段落数的 Lorem 文本（段落间以换行分隔）
    public static func generate(paragraphs: Int) -> String {
        guard paragraphs > 0 else { return "" }
        return (0..<paragraphs).map { _ in paragraph() }.joined(separator: "\n")
    }

    /// 生成一段：3~6 句，每句 8~14 词
    private static func paragraph() -> String {
        let sentenceCount = Int.random(in: 3...6)
        let sentences = (0..<sentenceCount).map { _ in sentence() }
        return sentences.joined(separator: " ")
    }

    /// 生成一句：首字母大写，句号结尾
    private static func sentence() -> String {
        let wordCount = Int.random(in: 8...14)
        let picked = (0..<wordCount).map { _ in words.randomElement() ?? "lorem" }
        // 靠后的词后加逗号制造自然停顿（随机 30%），一次 join 完成
        var commaIndex: Int?
        if wordCount > 10, Int.random(in: 0..<10) < 3 {
            commaIndex = Int.random(in: 4...(wordCount - 2))
        }
        let sentence = picked.enumerated().map { index, word in
            index == commaIndex ? word + "," : word
        }.joined(separator: " ")
        return sentence.prefix(1).uppercased() + sentence.dropFirst() + "."
    }
}
