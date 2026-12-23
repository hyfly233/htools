//
//  Percentage.swift
//  HLogic
//
//  Created by fly hy on 8/8/26.
//

import Foundation

// MARK: - 百分比计算器

/// 百分比计算器：百分比 / 部分 / 整体 / 变化率
public enum Percentage {
    /// 计算错误
    public enum CalcError: LocalizedError {
        case zeroDenominator
        case nonFinite

        public var errorDescription: String? {
            switch self {
            case .zeroDenominator:
                return "分母不能为 0"
            case .nonFinite:
                return "输入或结果必须是有限数字"
            }
        }
    }

    /// 部分 ÷ 整体 × 100
    public static func calculate(part: Double, whole: Double) throws -> Double {
        guard part.isFinite, whole.isFinite else { throw CalcError.nonFinite }
        guard whole != 0 else { throw CalcError.zeroDenominator }
        let result = part / whole * 100
        guard result.isFinite else { throw CalcError.nonFinite }
        return result
    }

    /// 百分比值（0...100）× 整体 ÷ 100
    public static func part(percent: Double, of whole: Double) throws -> Double {
        guard percent.isFinite, whole.isFinite else { throw CalcError.nonFinite }
        let result = whole * (percent / 100)
        guard result.isFinite else { throw CalcError.nonFinite }
        return result
    }

    /// 部分 ÷ 百分比 × 100
    public static func whole(part: Double, percent: Double) throws -> Double {
        guard part.isFinite, percent.isFinite else { throw CalcError.nonFinite }
        guard percent != 0 else { throw CalcError.zeroDenominator }
        let result = part / percent * 100
        guard result.isFinite else { throw CalcError.nonFinite }
        return result
    }

    /// 变化率：(新 - 旧) ÷ 旧 × 100
    public static func change(from old: Double, to new: Double) throws -> Double {
        guard old.isFinite, new.isFinite else { throw CalcError.nonFinite }
        guard old != 0 else { throw CalcError.zeroDenominator }
        let delta = new - old
        let result: Double
        if delta.isFinite {
            result = delta / old * 100
        } else {
            // 极端异号大数直接相减溢出时改用比值形式，避免误判 nonFinite
            result = (new / old - 1) * 100
        }
        guard result.isFinite else { throw CalcError.nonFinite }
        return result
    }
}
