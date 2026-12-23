//
//  UUIDGenerator.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - UUID 生成器

/// UUID v4 生成器（随机版本，128 位）
public enum UUIDGenerator {
    /// 单次批量生成上限（防止误调用耗尽内存）
    public static let maxBatchCount = 10_000

    /// 生成一个 v4 UUID（小写）
    public static func generateV4() -> String {
        UUID().uuidString.lowercased()
    }

    /// 批量生成 v4 UUID（小写；随机值重复概率极低）；count <= 0 返回空数组，超过上限截断
    public static func generateV4(count: Int) -> [String] {
        guard count > 0 else { return [] }
        let safeCount = min(count, maxBatchCount)
        return (0..<safeCount).map { _ in generateV4() }
    }
}
