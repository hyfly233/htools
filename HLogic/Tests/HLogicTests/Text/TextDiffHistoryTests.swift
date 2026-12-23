//
//  TextDiffHistoryTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 文本对比历史记录逻辑测试
final class TextDiffHistoryTests: XCTestCase {
    /// 新记录置顶且保留原内容
    func testRecordedPrependsEntry() throws {
        let old = Date(timeIntervalSince1970: 100)
        let entries = TextDiffHistory.recorded(oldText: "a", newText: "b", into: [], at: old)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].oldText, "a")
        XCTAssertEqual(entries[0].newText, "b")
        XCTAssertEqual(entries[0].createdAt, old)
    }

    /// 保存时记录名称（去除首尾空白），展示时优先使用名称
    func testRecordedStoresAndTrimsName() throws {
        let entries = TextDiffHistory.recorded(oldText: "a", newText: "b", name: "  版本一  ", into: [])
        XCTAssertEqual(entries[0].name, "版本一")
        XCTAssertEqual(entries[0].displayName, "版本一")
    }

    /// 未命名记录以预览兜底显示
    func testDisplayNameFallsBackToPreview() throws {
        let entry = TextDiffHistoryEntry(oldText: "原文", newText: "新文")
        XCTAssertEqual(entry.displayName, "原文 → 新文")
    }

    /// 相同内容再次记录且未给名称时保留原名称；给了新名称则更新
    func testRecordedPreservesOrUpdatesNameOnDuplicate() throws {
        var entries = TextDiffHistory.recorded(oldText: "a", newText: "b", name: "版本一", into: [])
        let id = entries[0].id
        entries = TextDiffHistory.recorded(oldText: "a", newText: "b", name: "  ", into: entries)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].name, "版本一")
        XCTAssertEqual(entries[0].id, id)

        entries = TextDiffHistory.recorded(oldText: "a", newText: "b", name: "版本二", into: entries)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].name, "版本二")
        XCTAssertEqual(entries[0].id, id)
    }

    /// 重命名只修改目标记录
    func testRenamedEntry() throws {
        var entries = TextDiffHistory.recorded(oldText: "a", newText: "b", into: [])
        entries = TextDiffHistory.recorded(oldText: "c", newText: "d", into: entries)
        let target = entries[1]
        let renamed = TextDiffHistory.renamed(id: target.id, name: " 新名称 ", in: entries)
        XCTAssertEqual(renamed[1].name, "新名称")
        XCTAssertEqual(renamed[0], entries[0])
    }

    /// 旧数据缺少 name 字段也能解码
    func testLegacyDecodeWithoutName() throws {
        let legacy = """
        [{"id":"11111111-1111-1111-1111-111111111111","oldText":"a","newText":"b","createdAt":0}]
        """
        let decoded = TextDiffHistory.decode(Data(legacy.utf8))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded[0].name, "")
        XCTAssertEqual(decoded[0].displayName, "a → b")
    }

    /// 单条损坏只跳过该条，其余记录保留
    func testDecodeSkipsCorruptEntries() throws {
        let encoder = JSONEncoder()
        let validJSON = String(data: try encoder.encode(TextDiffHistoryEntry(oldText: "ok", newText: "a")), encoding: .utf8)!
        let validJSON2 = String(data: try encoder.encode(TextDiffHistoryEntry(oldText: "ok", newText: "b")), encoding: .utf8)!
        let corruptJSON = #"{"id":"bad","oldText":123}"#
        let json = "[\(validJSON),\(corruptJSON),\(validJSON2)]"
        let decoded = TextDiffHistory.decode(Data(json.utf8))
        XCTAssertEqual(decoded.count, 2)
        XCTAssertEqual(decoded.map(\.newText), ["a", "b"])
    }

    /// 解码去重重复 id 并截断到 maxEntries
    func testDecodeDeduplicatesIDsAndCaps() throws {
        let sharedID = UUID()
        let duplicateEntries = [
            TextDiffHistoryEntry(id: sharedID, oldText: "a", newText: "b"),
            TextDiffHistoryEntry(id: sharedID, oldText: "c", newText: "d"),
        ]
        let decoded = TextDiffHistory.decode(try JSONEncoder().encode(duplicateEntries))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.oldText, "a")

        let many = (0..<(TextDiffHistory.maxEntries + 5)).map { TextDiffHistoryEntry(oldText: "o\($0)", newText: "n\($0)") }
        let capped = TextDiffHistory.decode(try JSONEncoder().encode(many))
        XCTAssertEqual(capped.count, TextDiffHistory.maxEntries)
    }

    /// CRLF 预览不携带 \r
    func testPreviewHandlesCRLF() throws {
        let entry = TextDiffHistoryEntry(oldText: "line1\r\nline2", newText: "")
        XCTAssertEqual(entry.oldPreview, "line1")
        XCTAssertEqual(entry.newPreview, "（空）")
    }

    /// 相同内容重新记录：保留原 id / 创建时间并移到最前；传入新名称时更新名称
    func testRecordedDeduplicatesAndMovesToFront() throws {
        let first = Date(timeIntervalSince1970: 100)
        let second = Date(timeIntervalSince1970: 200)
        let third = Date(timeIntervalSince1970: 300)
        var entries = TextDiffHistory.recorded(oldText: "a", newText: "b", into: [], at: first)
        let firstID = entries[0].id
        entries = TextDiffHistory.recorded(oldText: "c", newText: "d", into: entries, at: second)
        entries = TextDiffHistory.recorded(oldText: "a", newText: "b", into: entries, at: third)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].oldText, "a")
        XCTAssertEqual(entries[0].id, firstID)
        XCTAssertEqual(entries[0].createdAt, first)
        XCTAssertEqual(entries[1].oldText, "c")
    }

    /// 超过上限时丢弃最旧记录
    func testRecordedCapsAtMaxEntries() throws {
        var entries: [TextDiffHistoryEntry] = []
        for index in 0..<(TextDiffHistory.maxEntries + 5) {
            entries = TextDiffHistory.recorded(oldText: "old\(index)", newText: "new\(index)", into: entries)
        }
        XCTAssertEqual(entries.count, TextDiffHistory.maxEntries)
        XCTAssertEqual(entries.first?.oldText, "old\(TextDiffHistory.maxEntries + 4)")
        XCTAssertEqual(entries.last?.oldText, "old5")
    }

    /// 两侧都为空白不记录
    func testRecordedIgnoresBlankPair() throws {
        let entries = TextDiffHistory.recorded(oldText: "  \n", newText: "", into: [])
        XCTAssertTrue(entries.isEmpty)
    }

    /// 单侧为空仍记录（全部新增/删除是有效对比）
    func testRecordedKeepsOneSidedEntry() throws {
        let entries = TextDiffHistory.recorded(oldText: "", newText: "新增", into: [])
        XCTAssertEqual(entries.count, 1)
    }

    /// 按 id 删除指定记录
    func testRemovingEntry() throws {
        let entries = TextDiffHistory.recorded(oldText: "a", newText: "b", into: [])
        let removed = TextDiffHistory.removing(id: entries[0].id, from: entries)
        XCTAssertTrue(removed.isEmpty)
    }

    /// JSON 编解码往返一致，损坏数据返回空
    func testEncodeDecodeRoundTrip() throws {
        let entries = TextDiffHistory.recorded(oldText: "原文", newText: "新文", into: [])
        let data = TextDiffHistory.encode(entries)
        XCTAssertEqual(TextDiffHistory.decode(data), entries)
        XCTAssertTrue(TextDiffHistory.decode(Data("not-json".utf8)).isEmpty)
        XCTAssertTrue(TextDiffHistory.decode(nil).isEmpty)
    }

    /// 预览：空文本、空行、首行与超长截断
    func testPreview() throws {
        let empty = TextDiffHistoryEntry(oldText: "", newText: "   ")
        XCTAssertEqual(empty.oldPreview, "（空）")
        XCTAssertEqual(empty.newPreview, "（空）")

        let blankLine = TextDiffHistoryEntry(oldText: "\n第二行", newText: "x")
        XCTAssertEqual(blankLine.oldPreview, "（空行）")

        let long = String(repeating: "长", count: 70)
        let entry = TextDiffHistoryEntry(oldText: long + "\n后续", newText: "第一行\n第二行")
        XCTAssertEqual(entry.oldPreview, String(repeating: "长", count: 60) + "…")
        XCTAssertEqual(entry.newPreview, "第一行")
    }

    /// 重复路径同样维持 maxEntries 上限
    func testDuplicatePathRespectsMaxEntries() throws {
        var entries: [TextDiffHistoryEntry] = []
        for index in 0..<(TextDiffHistory.maxEntries + 3) {
            entries.append(TextDiffHistoryEntry(oldText: "o\(index)", newText: "n\(index)"))
        }
        let recorded = TextDiffHistory.recorded(oldText: entries.last!.oldText, newText: entries.last!.newText, into: entries)
        XCTAssertEqual(recorded.count, TextDiffHistory.maxEntries)
    }

    /// 首行空白后大量内容不做全量扫描且返回空行占位
    func testPreviewLeadingBlankLineBounded() throws {
        let entry = TextDiffHistoryEntry(oldText: "\n" + String(repeating: "x", count: 100_000), newText: "   ")
        XCTAssertEqual(entry.oldPreview, "（空行）")
        XCTAssertEqual(entry.newPreview, "（空）")
    }

    /// 前导空白达到上限时返回截断标记而非错误显示为空
    func testPreviewLeadingWhitespaceCapMarker() throws {
        let spaces = String(repeating: " ", count: 60)
        let content = TextDiffHistoryEntry(oldText: spaces + "hello", newText: spaces + "\nnext")
        XCTAssertEqual(content.oldPreview, "…")
        XCTAssertEqual(content.newPreview, "…")
    }

    /// 超过 maxEntries 后尾部的损坏条目仍会被检测到
    func testDecodeDetectsCorruptEntriesAfterCap() throws {
        let entries = (0..<TextDiffHistory.maxEntries).map {
            TextDiffHistoryEntry(oldText: "o\($0)", newText: "n\($0)")
        }
        let validData = try JSONEncoder().encode(entries)
        var json = String(data: validData, encoding: .utf8)!
        json.removeLast()
        json += #",{"id":"bad","oldText":123}]"#
        let result = TextDiffHistory.decodeResult(Data(json.utf8))
        XCTAssertEqual(result.entries.count, TextDiffHistory.maxEntries)
        XCTAssertTrue(result.hadCorruptEntries)
    }
}
