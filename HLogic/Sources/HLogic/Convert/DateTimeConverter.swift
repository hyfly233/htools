//
//  DateTimeConverter.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 日期时间转换

/// Unix 时间戳 ↔ 可读格式互转（时区可选）
public enum DateTimeConverter {
    /// 转换错误
    public enum ConvertError: LocalizedError {
        /// 时间戳超出可表示范围
        case invalidTimestamp
        /// 时间字符串无法解析
        case invalidDateString
        /// 未知时区标识
        case unknownTimeZone(String)

        public var errorDescription: String? {
            switch self {
            case .invalidTimestamp:
                return "时间戳超出支持范围（\(DateTimeConverter.minTimestamp) 秒 < ts < \(DateTimeConverter.maxTimestamp) 秒）"
            case .invalidDateString:
                return "无法解析的时间字符串（期望格式 yyyy-MM-dd HH:mm:ss）"
            case .unknownTimeZone(let id):
                return "未知时区：\(id)"
            }
        }
    }

    /// 格式化输出使用的固定格式
    private static let displayFormat = "yyyy-MM-dd HH:mm:ss"
    /// 支持的时间戳范围（闭开区间）
    private static let minTimestamp: TimeInterval = -1e10
    private static let maxTimestamp: TimeInterval = 1e11

    /// 时间戳 → 可读格式（指定时区）；超范围抛 ConvertError
    public static func format(timestamp: TimeInterval, timeZone: String) throws -> String {
        guard timestamp.isFinite, timestamp > minTimestamp, timestamp < maxTimestamp else {
            throw ConvertError.invalidTimestamp
        }
        let date = Date(timeIntervalSince1970: timestamp)
        let zone = try timeZoneObject(timeZone)
        return withFormatter(zone) { $0.string(from: date) }
    }

    /// 可读格式 → 时间戳（指定时区）；严格要求整个字符串与格式完全匹配且结果在支持范围
    public static func timestamp(from dateString: String, timeZone: String) throws -> TimeInterval {
        let zone = try timeZoneObject(timeZone)
        let trimmed = dateString.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed: Date? = withFormatter(zone) { formatter in
            guard let date = formatter.date(from: trimmed),
                  formatter.string(from: date) == trimmed else {
                return nil
            }
            return date
        }
        guard let date = parsed else {
            throw ConvertError.invalidDateString
        }
        let ts = date.timeIntervalSince1970
        guard ts.isFinite, ts > minTimestamp, ts < maxTimestamp else {
            throw ConvertError.invalidTimestamp
        }
        return ts
    }

    /// 当前时间戳（便捷）
    public static func now() -> TimeInterval {
        Date().timeIntervalSince1970
    }

    /// 解析时区标识；"UTC"/"本地" 等别名忽略大小写
    private static func timeZoneObject(_ id: String) throws -> TimeZone {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "utc", "gmt":
            return TimeZone(secondsFromGMT: 0)!
        case "本地", "local":
            return TimeZone.current
        default:
            guard let zone = TimeZone(identifier: trimmed) else {
                throw ConvertError.unknownTimeZone(trimmed)
            }
            return zone
        }
    }

    private static let formatterLock = NSLock()
    nonisolated(unsafe) private static var formatterCache: [String: DateFormatter] = [:]

    /// 在锁内构建/复用并实际执行 DateFormatter 操作，避免缓存实例逃逸后被并发使用
    private static func withFormatter<T>(_ zone: TimeZone, _ body: (DateFormatter) throws -> T) rethrows -> T {
        let key = "\(displayFormat)|\(zone.identifier)"
        formatterLock.lock()
        defer { formatterLock.unlock() }
        let formatter: DateFormatter
        if let cached = formatterCache[key] {
            formatter = cached
        } else {
            let created = DateFormatter()
            created.locale = Locale(identifier: "en_US_POSIX")
            created.timeZone = zone
            created.dateFormat = displayFormat
            formatterCache[key] = created
            formatter = created
        }
        return try body(formatter)
    }
}
