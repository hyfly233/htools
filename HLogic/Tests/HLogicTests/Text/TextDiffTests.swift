//
//  TextDiffTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 文本差异对比逻辑测试（行级 LCS）
final class TextDiffTests: XCTestCase {
    /// 完全相同的文本：全部 equal
    func testIdenticalTexts() throws {
        let ops = TextDiff.diff(old: "a\nb\nc", new: "a\nb\nc")
        XCTAssertEqual(ops.count, 3)
        XCTAssertTrue(ops.allSatisfy { $0.kind == .equal })
    }

    /// 只有新增行
    func testInsertOnly() throws {
        let ops = TextDiff.diff(old: "a\nc", new: "a\nb\nc")
        XCTAssertEqual(ops.filter { $0.kind == .insert }.count, 1)
        XCTAssertEqual(ops.first { $0.kind == .insert }?.newLine, "b")
        // 新增行不带旧行号
        XCTAssertNil(ops.first { $0.kind == .insert }?.oldLineNumber)
    }

    /// 只有删除行
    func testDeleteOnly() throws {
        let ops = TextDiff.diff(old: "a\nb\nc", new: "a\nc")
        XCTAssertEqual(ops.filter { $0.kind == .delete }.count, 1)
        XCTAssertEqual(ops.first { $0.kind == .delete }?.oldLine, "b")
        XCTAssertNil(ops.first { $0.kind == .delete }?.newLineNumber)
    }

    /// 修改一行：相邻 delete + insert
    func testReplaceLine() throws {
        let ops = TextDiff.diff(old: "a\nX\nc", new: "a\nY\nc")
        let changed = ops.filter { $0.kind != .equal }
        XCTAssertEqual(changed.count, 2)
        XCTAssertTrue(changed.contains { $0.kind == .delete && $0.oldLine == "X" })
        XCTAssertTrue(changed.contains { $0.kind == .insert && $0.newLine == "Y" })
    }

    /// 行号正确性：equal 行两侧行号对应
    func testLineNumbers() throws {
        let ops = TextDiff.diff(old: "l1\nl2\nl3", new: "l1\nl3")
        let firstEqual = ops.first { $0.kind == .equal }
        XCTAssertEqual(firstEqual?.oldLineNumber, 1)
        XCTAssertEqual(firstEqual?.newLineNumber, 1)
        let lastEqual = ops.last { $0.kind == .equal }
        XCTAssertEqual(lastEqual?.oldLineNumber, 3)
        XCTAssertEqual(lastEqual?.newLineNumber, 2)
    }

    /// 空文本边界：一侧为空
    func testEmptySides() throws {
        let insertAll = TextDiff.diff(old: "", new: "a\nb")
        XCTAssertEqual(insertAll.count, 2)
        XCTAssertTrue(insertAll.allSatisfy { $0.kind == .insert })

        let deleteAll = TextDiff.diff(old: "a\nb", new: "")
        XCTAssertEqual(deleteAll.count, 2)
        XCTAssertTrue(deleteAll.allSatisfy { $0.kind == .delete })

        let bothEmpty = TextDiff.diff(old: "", new: "")
        XCTAssertTrue(bothEmpty.isEmpty)
    }

    /// 尾部空行保留（omittingEmptySubsequences: false）
    func testTrailingEmptyLine() throws {
        let ops = TextDiff.diff(old: "a\n", new: "a\nb\n")
        XCTAssertTrue(ops.contains { $0.kind == .insert && $0.newLine == "b" })
        // 最后的空行参与 diff
        XCTAssertTrue(ops.contains { $0.newLine == "" })
    }

    /// 大文本仅中间一处修改：公共前后缀裁剪后精确对比，行号保持原值
    func testLargeTextUsesPrefixSuffixTrimming() throws {
        let old = (0..<5000).map { "line \($0)" }
        var new = old
        new[2500] = "changed"
        let ops = TextDiff.diff(oldLines: old, newLines: new)
        XCTAssertEqual(ops.filter { $0.kind == .equal }.count, 4999)
        XCTAssertEqual(ops.filter { $0.kind == .delete }.count, 1)
        XCTAssertEqual(ops.filter { $0.kind == .insert }.count, 1)
        let delete = ops.first { $0.kind == .delete }
        XCTAssertEqual(delete?.oldLine, "line 2500")
        XCTAssertEqual(delete?.oldLineNumber, 2501)
        let insert = ops.first { $0.kind == .insert }
        XCTAssertEqual(insert?.newLine, "changed")
        XCTAssertEqual(insert?.newLineNumber, 2501)
        let lastEqual = ops.last { $0.kind == .equal }
        XCTAssertEqual(lastEqual?.oldLineNumber, 5000)
        XCTAssertEqual(lastEqual?.newLineNumber, 5000)
    }

    /// 中间区超过 DP 上限且差异很少：Myers 精确对比，并保留前后缀偏移行号
    func testLargeTextUsesMyersWithTrimmedOffsets() throws {
        let old = (0..<1600).map { "line \($0)" }
        var new = old
        new[10] = "changed head"
        new[1590] = "changed tail"
        let ops = TextDiff.diff(oldLines: old, newLines: new)
        // 前缀 10 行、后缀 9 行；中间 1581×1581 ≈ 2.5M > DP 上限，走 Myers（D=4）
        XCTAssertEqual(ops.filter { $0.kind == .equal }.count, 1598)
        XCTAssertEqual(ops.filter { $0.kind == .delete }.count, 2)
        XCTAssertEqual(ops.filter { $0.kind == .insert }.count, 2)
        XCTAssertEqual(ops.first?.oldLineNumber, 1)
        XCTAssertEqual(ops.last?.oldLineNumber, 1600)
        XCTAssertEqual(ops.last?.newLineNumber, 1600)
        let changedDeletes = ops.filter { $0.kind == .delete }
        XCTAssertEqual(changedDeletes.compactMap(\.oldLineNumber), [11, 1591])
        // 所有 equal 的旧/新行号必须对应同一原始行索引
        for op in ops where op.kind == .equal {
            XCTAssertEqual(op.oldLine, op.newLine)
            XCTAssertEqual(op.oldLineNumber, op.newLineNumber)
        }
    }

    /// Myers 路径重建：按操作序列能还原原文与新文，且行号连续递增
    func testMyersOperationsRebuildInputs() throws {
        let old = (0..<1600).map { "line \($0)" }
        var new = old
        new.removeSubrange(20..<25)
        new.insert(contentsOf: ["inserted A", "inserted B"], at: 30)
        new[1500] = "changed middle"
        new.append("inserted tail")
        // 改动分布在中前部与尾部附近且中间跨度大，走 Myers
        let ops = TextDiff.diff(oldLines: old, newLines: new)
        XCTAssertEqual(ops.compactMap(\.oldLine), old)
        XCTAssertEqual(ops.compactMap(\.newLine), new)
        XCTAssertEqual(ops.compactMap(\.oldLineNumber), Array(1...old.count))
        XCTAssertEqual(ops.compactMap(\.newLineNumber), Array(1...new.count))
    }

    /// 中间区差异超过 Myers 上限：中间整段降级为全删+全增，公共前后缀仍保留
    func testOversizedDifferentMiddleFallsBack() throws {
        let old = ["same-head"] + (0..<1600).map { "old-\($0)" } + ["same-tail"]
        let new = ["same-head"] + (0..<1600).map { "new-\($0)" } + ["same-tail"]
        let ops = TextDiff.diff(oldLines: old, newLines: new)
        XCTAssertEqual(ops.count, 2 + 1600 + 1600)
        XCTAssertEqual(ops.filter { $0.kind == .equal }.count, 2)
        XCTAssertEqual(ops.filter { $0.kind == .delete }.count, 1600)
        XCTAssertEqual(ops.filter { $0.kind == .insert }.count, 1600)
        XCTAssertEqual(ops.first?.kind, .equal)
        XCTAssertEqual(ops.first?.oldLineNumber, 1)
        XCTAssertEqual(ops.last?.kind, .equal)
        XCTAssertEqual(ops.last?.oldLineNumber, 1602)
        XCTAssertEqual(ops.last?.newLineNumber, 1602)
    }

    /// CRLF/CR 文档按行拆分
    func testCRLFAndCRLineSplitting() throws {
        let ops = TextDiff.diff(old: "a\r\nb\r\nc", new: "a\r\nB\r\nc")
        XCTAssertEqual(ops.filter { $0.kind == .equal }.count, 2)
        XCTAssertEqual(ops.filter { $0.kind == .delete }.first?.oldLine, "b")
        XCTAssertEqual(ops.filter { $0.kind == .insert }.first?.newLine, "B")
        let crOps = TextDiff.diff(old: "a\rb", new: "a\rB")
        XCTAssertEqual(crOps.filter { $0.kind == .equal }.count, 1)
    }

    /// DP 替换行顺序统一为 delete 在前 insert 在后
    func testReplaceOrderDeleteBeforeInsert() throws {
        let ops = TextDiff.diff(old: "a\nX\nc", new: "a\nY\nc")
        let changed = ops.filter { $0.kind != .equal }.map(\.kind)
        XCTAssertEqual(changed, [.delete, .insert])
    }

    /// 取消回调返回 true 时中止并返回空数组
    func testCancellationHook() throws {
        let old = (0..<100).map { "line \($0)" }
        let new = (0..<100).map { "line \($0 % 50)" }
        XCTAssertTrue(TextDiff.diff(oldLines: old, newLines: new, shouldCancel: { true }).isEmpty)
    }

    /// 大中间区纯插入/删除（Myers D=2）正确重建并保持行号递增
    func testMyersInsertDeleteOnlyLargeMiddle() throws {
        let old = (0..<1500).map { "line \($0)" }
        var new = old.dropLast()
        new.insert("inserted", at: 0)
        let ops = TextDiff.diff(oldLines: old, newLines: Array(new))
        XCTAssertEqual(ops.compactMap(\.oldLine), old)
        XCTAssertEqual(ops.compactMap(\.newLine), Array(new))
        XCTAssertEqual(ops.compactMap(\.oldLineNumber), Array(1...old.count))
        XCTAssertEqual(ops.compactMap(\.newLineNumber), Array(1...new.count))
        XCTAssertEqual(ops.filter { $0.kind == .delete }.count, 1)
        XCTAssertEqual(ops.filter { $0.kind == .insert }.count, 1)
    }

    /// Unicode 行分隔符按换行拆分
    func testUnicodeNewlineSplitting() throws {
        let ops = TextDiff.diff(old: "a\u{2028}b", new: "a\u{2028}B")
        XCTAssertEqual(ops.filter { $0.kind == .equal }.count, 1)
        XCTAssertEqual(ops.filter { $0.kind == .delete }.count, 1)
        XCTAssertEqual(ops.filter { $0.kind == .insert }.count, 1)
    }

    /// 前后缀同时存在时中间 Myers/DP 的行号偏移保持严格递增且 equal 两侧一致
    func testLineNumberInvariantWithPrefixAndSuffix() throws {
        let old = (0..<1600).map { "line \($0)" }
        var new = old
        new.remove(at: 500)
        new.insert("inserted", at: 800)
        new[1000] = "changed"
        let ops = TextDiff.diff(oldLines: old, newLines: new)
        XCTAssertEqual(ops.compactMap(\.oldLine), old)
        XCTAssertEqual(ops.compactMap(\.newLine), new)
        XCTAssertEqual(ops.compactMap(\.oldLineNumber), Array(1...old.count))
        XCTAssertEqual(ops.compactMap(\.newLineNumber), Array(1...new.count))
        for op in ops where op.kind == .equal {
            XCTAssertEqual(op.oldLine, op.newLine)
            XCTAssertNotNil(op.oldLineNumber)
            XCTAssertNotNil(op.newLineNumber)
        }
    }

    /// 空串与换行结尾契约：尾部换行产生一个空行
    func testEmptyAndTrailingNewlineContract() throws {
        XCTAssertTrue(TextDiff.diff(old: "", new: "").isEmpty)
        let ops = TextDiff.diff(old: "a\n", new: "a")
        XCTAssertEqual(ops.filter { $0.kind == .delete }.first?.oldLine, "")
        XCTAssertEqual(ops.filter { $0.kind == .delete }.first?.oldLineNumber, 2)
    }
}
