//
//  TextDiff.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 文本差异对比（行级 diff）

/// 行级 diff：公共前后缀裁剪 + 小文本 LCS DP + 大文本 Myers（超限降级为整段替换）
///
/// 1. 先裁掉原文/新文相同的开头与结尾行，只对中间差异区计算；
/// 2. 中间区行列积不超过 `maxCells` 时走经典 LCS 动态规划；
/// 3. 超过时走 Myers O((N+M)×D) 算法，编辑距离超过 `maxEditDistance` 则中间区整段替换。
/// 所有阶段都保留精确行号；降级只影响中间差异区的细粒度对齐。
public enum TextDiff {
    /// DP 表允许的最大单元数（约 2M = 1400×1400 行）
    private static let maxCells = 2_000_000
    /// Myers 允许的最大编辑距离（删除+新增行数），控制时间与回溯内存上限
    private static let maxEditDistance = 1_500

    /// 单行操作
    public struct Operation: Equatable, Sendable {
        /// 操作类型
        public enum Kind: Equatable, Sendable {
            /// 两侧相同（上下文）
            case equal
            /// 仅新文存在（新增）
            case insert
            /// 仅原文存在（删除）
            case delete
        }

        public let kind: Kind
        /// 原文行内容（equal/delete 有值）
        public let oldLine: String?
        /// 新文行内容（equal/insert 有值）
        public let newLine: String?
        /// 原文行号（1-based，equal/delete 有值）
        public let oldLineNumber: Int?
        /// 新文行号（1-based，equal/insert 有值）
        public let newLineNumber: Int?

        public init(kind: Kind, oldLine: String?, newLine: String?, oldLineNumber: Int?, newLineNumber: Int?) {
            self.kind = kind
            self.oldLine = oldLine
            self.newLine = newLine
            self.oldLineNumber = oldLineNumber
            self.newLineNumber = newLineNumber
        }
    }

    /// 对比两段文本，返回行级操作序列；shouldCancel 返回 true 时中止并返回空数组
    public static func diff(old: String, new: String, shouldCancel: (() -> Bool)? = nil) -> [Operation] {
        if shouldCancel?() == true { return [] }
        // 注意：空串特判；按任意换行符拆分以支持 CRLF/CR，并保留尾部空行
        let oldLines = old.isEmpty
            ? []
            : old.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }).map(String.init)
        let newLines = new.isEmpty
            ? []
            : new.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }).map(String.init)
        return diff(oldLines: oldLines, newLines: newLines, shouldCancel: shouldCancel)
    }

    /// 对比行数组（测试入口，便于直接断言）；shouldCancel 返回 true 时中止并返回空数组
    public static func diff(oldLines: [String], newLines: [String], shouldCancel: (() -> Bool)? = nil) -> [Operation] {
        diffRange(oldLines: oldLines, newLines: newLines, oldOffset: 0, newOffset: 0, shouldCancel: shouldCancel)
    }

    // MARK: 主流程（裁剪 + 分派）

    /// 对完整行数组做公共前后缀裁剪后分派到 DP / Myers / 降级
    private static func diffRange(
        oldLines: [String],
        newLines: [String],
        oldOffset: Int,
        newOffset: Int,
        shouldCancel: (() -> Bool)?
    ) -> [Operation] {
        if shouldCancel?() == true { return [] }
        let oldCount = oldLines.count
        let newCount = newLines.count

        // 一侧为空：直接全增/全删
        if oldCount == 0 {
            var ops: [Operation] = []
            for (index, line) in newLines.enumerated() {
                if index & 0x3FF == 0, shouldCancel?() == true { return [] }
                ops.append(Operation(
                    kind: .insert,
                    oldLine: nil,
                    newLine: line,
                    oldLineNumber: nil,
                    newLineNumber: newOffset + index + 1
                ))
            }
            return ops
        }
        if newCount == 0 {
            var ops: [Operation] = []
            for (index, line) in oldLines.enumerated() {
                if index & 0x3FF == 0, shouldCancel?() == true { return [] }
                ops.append(Operation(
                    kind: .delete,
                    oldLine: line,
                    newLine: nil,
                    oldLineNumber: oldOffset + index + 1,
                    newLineNumber: nil
                ))
            }
            return ops
        }

        // 公共前缀：开头逐行相同，无需参与后续 diff
        var prefix = 0
        while prefix < oldCount, prefix < newCount, oldLines[prefix] == newLines[prefix] {
            if prefix & 0x3FF == 0, shouldCancel?() == true { return [] }
            prefix += 1
        }
        // 公共后缀：结尾逐行相同（不能与前缀重叠）
        var suffix = 0
        while suffix < oldCount - prefix,
              suffix < newCount - prefix,
              oldLines[oldCount - 1 - suffix] == newLines[newCount - 1 - suffix] {
            if suffix & 0x3FF == 0, shouldCancel?() == true { return [] }
            suffix += 1
        }

        var ops: [Operation] = []
        ops.reserveCapacity(oldCount + newCount - min(prefix, suffix) * 2)

        // 前缀 equal
        if prefix > 0 {
            for index in 0..<prefix {
                if index & 0x3FF == 0, shouldCancel?() == true { return [] }
                ops.append(Operation(
                    kind: .equal,
                    oldLine: oldLines[index],
                    newLine: newLines[index],
                    oldLineNumber: oldOffset + index + 1,
                    newLineNumber: newOffset + index + 1
                ))
            }
        }

        // 中间差异区
        let oldMiddle = Array(oldLines[prefix..<(oldCount - suffix)])
        let newMiddle = Array(newLines[prefix..<(newCount - suffix)])
        let middleOldOffset = oldOffset + prefix
        let middleNewOffset = newOffset + prefix
        ops.append(contentsOf: diffMiddle(
            oldLines: oldMiddle,
            newLines: newMiddle,
            oldOffset: middleOldOffset,
            newOffset: middleNewOffset,
            shouldCancel: shouldCancel
        ))
        if shouldCancel?() == true { return [] }

        // 后缀 equal
        if suffix > 0 {
            let oldStart = oldCount - suffix
            let newStart = newCount - suffix
            for index in 0..<suffix {
                if index & 0x3FF == 0, shouldCancel?() == true { return [] }
                ops.append(Operation(
                    kind: .equal,
                    oldLine: oldLines[oldStart + index],
                    newLine: newLines[newStart + index],
                    oldLineNumber: oldOffset + oldStart + index + 1,
                    newLineNumber: newOffset + newStart + index + 1
                ))
            }
        }

        return ops
    }

    /// 处理裁剪后的中间差异区：空侧直出 / DP / Myers / 整段替换降级
    private static func diffMiddle(
        oldLines: [String],
        newLines: [String],
        oldOffset: Int,
        newOffset: Int,
        shouldCancel: (() -> Bool)?
    ) -> [Operation] {
        if shouldCancel?() == true { return [] }
        let oldCount = oldLines.count
        let newCount = newLines.count

        if oldCount == 0 {
            var ops: [Operation] = []
            for (index, line) in newLines.enumerated() {
                if index & 0x3FF == 0, shouldCancel?() == true { return [] }
                ops.append(Operation(kind: .insert, oldLine: nil, newLine: line, oldLineNumber: nil, newLineNumber: newOffset + index + 1))
            }
            return ops
        }
        if newCount == 0 {
            var ops: [Operation] = []
            for (index, line) in oldLines.enumerated() {
                if index & 0x3FF == 0, shouldCancel?() == true { return [] }
                ops.append(Operation(kind: .delete, oldLine: line, newLine: nil, oldLineNumber: oldOffset + index + 1, newLineNumber: nil))
            }
            return ops
        }

        // 小中间区：LCS 动态规划（按实际分配的 (n+1)*(m+1) 单元数设限）
        let rows = oldCount + 1
        let cols = newCount + 1
        // 用除法判断避免 (rows * cols) 溢出；实际分配单元数不超过 maxCells
        if rows <= maxCells / max(1, cols) {
            return diffDP(oldLines: oldLines, newLines: newLines, oldOffset: oldOffset, newOffset: newOffset, shouldCancel: shouldCancel)
        }

        // 大中间区：Myers 稀疏差异路径（差异行数受限时非常快）
        if let myersOps = diffMyers(oldLines: oldLines, newLines: newLines, oldOffset: oldOffset, newOffset: newOffset, shouldCancel: shouldCancel) {
            return myersOps
        }
        if shouldCancel?() == true { return [] }

        // 兜底：差异过大（完全不同的长文本）时中间区整段替换，保留公共前后缀
        return fallbackReplaceMiddle(oldLines: oldLines, newLines: newLines, oldOffset: oldOffset, newOffset: newOffset, shouldCancel: shouldCancel)
    }

    // MARK: LCS DP

    /// 经典 LCS 动态规划（用于较小的中间区）
    private static func diffDP(
        oldLines: [String],
        newLines: [String],
        oldOffset: Int,
        newOffset: Int,
        shouldCancel: (() -> Bool)?
    ) -> [Operation] {
        let n = oldLines.count
        let m = newLines.count

        // 先映射为整数 token，DP 内只比较 Int
        var tokenTable: [String: Int] = [:]
        tokenTable.reserveCapacity(n + m)
        var nextToken = 0
        var oldTokens: [Int] = []
        oldTokens.reserveCapacity(n)
        for line in oldLines {
            if oldTokens.count & 0x3FF == 0, shouldCancel?() == true { return [] }
            if let token = tokenTable[line] {
                oldTokens.append(token)
            } else {
                tokenTable[line] = nextToken
                oldTokens.append(nextToken)
                nextToken += 1
            }
        }
        var newTokens: [Int] = []
        newTokens.reserveCapacity(m)
        for line in newLines {
            if newTokens.count & 0x3FF == 0, shouldCancel?() == true { return [] }
            if let token = tokenTable[line] {
                newTokens.append(token)
            } else {
                tokenTable[line] = nextToken
                newTokens.append(nextToken)
                nextToken += 1
            }
        }

        // DP 表使用一维连续缓冲，避免偏斜输入分配上百万行数组
        let cols = m + 1
        let rows = n + 1
        var dp = [Int](repeating: 0, count: rows * cols)
        for i in 1...n {
            if shouldCancel?() == true { return [] }
            let rowBase = i * cols
            let prevBase = (i - 1) * cols
            for j in 1...m {
                if j & 0x3FF == 0, shouldCancel?() == true { return [] }
                if oldTokens[i - 1] == newTokens[j - 1] {
                    dp[rowBase + j] = dp[prevBase + j - 1] + 1
                } else {
                    dp[rowBase + j] = max(dp[prevBase + j], dp[rowBase + j - 1])
                }
            }
        }

        // 回溯生成操作序列（自底向上，保持行号递增）
        var reversed: [Operation] = []
        var i = n
        var j = m
        while i > 0, j > 0 {
            if shouldCancel?() == true { return [] }
            if oldTokens[i - 1] == newTokens[j - 1] {
                reversed.append(Operation(
                    kind: .equal,
                    oldLine: oldLines[i - 1],
                    newLine: newLines[j - 1],
                    oldLineNumber: oldOffset + i,
                    newLineNumber: newOffset + j
                ))
                i -= 1
                j -= 1
            } else if dp[(i - 1) * cols + j] > dp[i * cols + j - 1] {
                reversed.append(Operation(
                    kind: .delete,
                    oldLine: oldLines[i - 1],
                    newLine: nil,
                    oldLineNumber: oldOffset + i,
                    newLineNumber: nil
                ))
                i -= 1
            } else {
                reversed.append(Operation(
                    kind: .insert,
                    oldLine: nil,
                    newLine: newLines[j - 1],
                    oldLineNumber: nil,
                    newLineNumber: newOffset + j
                ))
                j -= 1
            }
        }
        while i > 0 {
            reversed.append(Operation(
                kind: .delete,
                oldLine: oldLines[i - 1],
                newLine: nil,
                oldLineNumber: oldOffset + i,
                newLineNumber: nil
            ))
            i -= 1
        }
        while j > 0 {
            reversed.append(Operation(
                kind: .insert,
                oldLine: nil,
                newLine: newLines[j - 1],
                oldLineNumber: nil,
                newLineNumber: newOffset + j
            ))
            j -= 1
        }
        reversed.reverse()
        return reversed
    }

    // MARK: Myers diff

    /// Myers O((N+M)×D) 算法；超过 `maxEditDistance` 返回 nil 交给降级
    ///
    /// 只对中间区做行 token 化，比较整数而非字符串；`trace` 每轮只保存当前 k 范围，内存 O(D²)。
    private static func diffMyers(
        oldLines: [String],
        newLines: [String],
        oldOffset: Int,
        newOffset: Int,
        shouldCancel: (() -> Bool)?
    ) -> [Operation]? {
        let n = oldLines.count
        let m = newLines.count
        let nPlusM = max(1, n + m)
        // 同时按操作预算限制编辑距离，避免超大中间区 × D=1500 产生数十亿次比较
        let workBudgetLimit = max(1, 50_000_000 / nPlusM)
        let limit = min(maxEditDistance, n + m, workBudgetLimit)

        // 行内容 → 整数 token（同一行只比较整数）
        var tokenTable: [String: Int] = [:]
        tokenTable.reserveCapacity(n + m)
        var nextToken = 0

        var oldTokens: [Int] = []
        oldTokens.reserveCapacity(n)
        for line in oldLines {
            if oldTokens.count & 0x3FF == 0, shouldCancel?() == true { return [] }
            if let token = tokenTable[line] {
                oldTokens.append(token)
            } else {
                tokenTable[line] = nextToken
                oldTokens.append(nextToken)
                nextToken += 1
            }
        }

        var newTokens: [Int] = []
        newTokens.reserveCapacity(m)
        for line in newLines {
            if newTokens.count & 0x3FF == 0, shouldCancel?() == true { return [] }
            if let token = tokenTable[line] {
                newTokens.append(token)
            } else {
                tokenTable[line] = nextToken
                newTokens.append(nextToken)
                nextToken += 1
            }
        }

        // v 的下标偏移：k 的范围是 [-limit, limit]，两侧各留 1 个哨兵位
        let offset = limit + 1
        var v = [Int](repeating: 0, count: 2 * limit + 3)
        var trace: [[Int]] = []
        trace.reserveCapacity(limit + 1)
        var foundD: Int?

        outer: for d in 0...limit {
            if shouldCancel?() == true { return nil }
            inner: for k in stride(from: -d, through: d, by: 2) {
                let index = offset + k
                var x: Int
                if k == -d || (k != d && v[index - 1] < v[index + 1]) {
                    // 向下走：新增新文一行
                    x = v[index + 1]
                } else {
                    // 向右走：删除原文一行
                    x = v[index - 1] + 1
                }
                var y = x - k
                while x < n && y < m && oldTokens[x] == newTokens[y] {
                    if x & 0x3FF == 0, shouldCancel?() == true { return nil }
                    x += 1
                    y += 1
                }
                v[index] = x
                if x >= n && y >= m {
                    foundD = d
                    break inner
                }
            }

            // 只保存本轮同奇偶的 k 值（d+1 项），回溯不会读取另一半
            var snapshot: [Int] = []
            snapshot.reserveCapacity(d + 1)
            for k in stride(from: -d, through: d, by: 2) {
                snapshot.append(v[offset + k])
            }
            trace.append(snapshot)

            if foundD != nil {
                break outer
            }
        }

        guard let finalD = foundD else { return nil }

        // 回溯：从 (n, m) 沿 trace 反推到 (0, 0)
        // 契约：trace[d-1] 存的是第 d-1 轮同奇偶 k 值，回溯只会读取该快照；
        // 最终命中轮 d 的 snapshot 不参与回溯，d=0 时直接走全等对角线。
        var reversedOps: [Operation] = []
        reversedOps.reserveCapacity(n + m)
        var x = n
        var y = m

        for d in stride(from: finalD, through: 0, by: -1) {
            let k = x - y
            let prevX: Int
            let prevY: Int

            if d == 0 {
                prevX = 0
                prevY = 0
            } else {
                let prevSnapshot = trace[d - 1]
                let prevOffset = d - 1
                let prevK: Int
                if k == -d {
                    prevK = k + 1
                } else if k == d {
                    prevK = k - 1
                } else {
                    let left = prevSnapshot[(k - 1 + prevOffset) / 2]
                    let right = prevSnapshot[(k + 1 + prevOffset) / 2]
                    prevK = left < right ? k + 1 : k - 1
                }
                prevX = prevSnapshot[(prevK + prevOffset) / 2]
                prevY = prevX - prevK
            }

            // 对角线：相同行（equal）
            while x > prevX && y > prevY {
                if x & 0x3FF == 0, shouldCancel?() == true { return nil }
                x -= 1
                y -= 1
                reversedOps.append(Operation(
                    kind: .equal,
                    oldLine: oldLines[x],
                    newLine: newLines[y],
                    oldLineNumber: oldOffset + x + 1,
                    newLineNumber: newOffset + y + 1
                ))
            }

            // 一步编辑：删除（x 前进）或新增（y 前进）
            if d > 0 {
                if x == prevX {
                    y -= 1
                    reversedOps.append(Operation(
                        kind: .insert,
                        oldLine: nil,
                        newLine: newLines[y],
                        oldLineNumber: nil,
                        newLineNumber: newOffset + y + 1
                    ))
                } else {
                    x -= 1
                    reversedOps.append(Operation(
                        kind: .delete,
                        oldLine: oldLines[x],
                        newLine: nil,
                        oldLineNumber: oldOffset + x + 1,
                        newLineNumber: nil
                    ))
                }
            }
        }

        reversedOps.reverse()
        return reversedOps
    }

    // MARK: 降级兜底

    /// 中间区整段替换：原文全删 + 新文全增（前后缀由外层保留）
    private static func fallbackReplaceMiddle(
        oldLines: [String],
        newLines: [String],
        oldOffset: Int,
        newOffset: Int,
        shouldCancel: (() -> Bool)? = nil
    ) -> [Operation] {
        var ops: [Operation] = []
        ops.reserveCapacity(oldLines.count + newLines.count)
        for (index, line) in oldLines.enumerated() {
            if index & 0x3FF == 0, shouldCancel?() == true { return [] }
            ops.append(Operation(
                kind: .delete,
                oldLine: line,
                newLine: nil,
                oldLineNumber: oldOffset + index + 1,
                newLineNumber: nil
            ))
        }
        for (index, line) in newLines.enumerated() {
            if index & 0x3FF == 0, shouldCancel?() == true { return [] }
            ops.append(Operation(
                kind: .insert,
                oldLine: nil,
                newLine: line,
                oldLineNumber: nil,
                newLineNumber: newOffset + index + 1
            ))
        }
        return ops
    }
}
