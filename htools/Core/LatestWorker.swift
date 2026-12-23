//
//  LatestWorker.swift
//  htools
//
//  Created by fly hy on 8/16/26.
//

import Foundation

// MARK: - 串行最新请求后台执行器

/// 串行最新请求执行器：同一时间最多运行一个后台任务，运行期间的新请求只保留最新一个。
///
/// - 新提交会取消正在运行的旧任务（若计算支持取消回调可尽快中止），并把最新请求放入 pending；
/// - 旧任务结束后才启动最新请求，避免并发重叠与过期结果写回；
/// - 结果只在 generation 仍为最新时回主线程交付。
@MainActor
final class LatestWorker<Request: Sendable, Result: Sendable> {
    private struct Job {
        let request: Request
        let generation: Int
        let onResult: @MainActor @Sendable (Result) -> Void
    }

    private let work: @Sendable (Request, @escaping @Sendable () -> Bool) -> Result
    private var pending: Job?
    private var runningTask: Task<Void, Never>?
    private var isRunning = false
    private var generation = 0

    init(work: @escaping @Sendable (Request, @escaping @Sendable () -> Bool) -> Result) {
        self.work = work
    }

    /// 提交最新请求；若已有任务在运行则取消它，等待其结束后再启动最新请求
    func submit(_ request: Request, onResult: @escaping @MainActor @Sendable (Result) -> Void) {
        generation &+= 1
        pending = Job(request: request, generation: generation, onResult: onResult)
        if isRunning {
            runningTask?.cancel()
        } else {
            startNext()
        }
    }

    /// 取消当前与待执行任务
    func cancel() {
        generation &+= 1
        pending = nil
        runningTask?.cancel()
    }

    private func startNext() {
        guard let job = pending else {
            isRunning = false
            return
        }
        pending = nil
        isRunning = true
        let work = self.work
        runningTask = Task.detached(priority: .userInitiated) { [weak self] in
            let isCancelled: @Sendable () -> Bool = { Task.isCancelled }
            let result: Result? = Task.isCancelled ? nil : work(job.request, isCancelled)
            let cancelled = Task.isCancelled
            await MainActor.run { [weak self] in
                guard let self else { return }
                if let result, !cancelled, self.generation == job.generation {
                    job.onResult(result)
                }
                self.runningTask = nil
                self.startNext()
            }
        }
    }
}
