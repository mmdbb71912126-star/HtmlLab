//
//  HtmlLabApp.swift
//  HtmlLab
//
//  HTML 工坊：写 HTML → 实时预览 → 导出 / 用 DeepSeek 生成和修改。
//

import SwiftUI

@main
struct HtmlLabApp: App {

    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .onOpenURL { url in
                    model.handleIncoming(url: url)
                }
        }
    }
}

struct RootView: View {

    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.tab) {
            WorkspaceView()
                .tabItem { Label("工作台", systemImage: "hammer.fill") }
                .tag(0)

            LibraryView()
                .tabItem { Label("文件", systemImage: "folder.fill") }
                .tag(1)

            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(Color(red: 0.36, green: 0.31, blue: 0.92))
        .overlay(alignment: .top) {
            if let toast = model.toast {
                Text(toast)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.toast)
    }
}
