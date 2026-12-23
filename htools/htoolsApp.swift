//
//  htoolsApp.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI

@main
struct htoolsApp: App {
    /// 全局应用状态（@Observable，注入环境供全视图共享）
    @State private var appState = AppState()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("htools", id: "main") {
            ContentView()
                .environment(appState)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建窗口") {
                    openWindow(id: "main")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }
}
