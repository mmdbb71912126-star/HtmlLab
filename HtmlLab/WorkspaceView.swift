//
//  WorkspaceView.swift
//  HtmlLab
//
//  工作台：左边写代码，右边实时预览；窄屏时用分段控件在编辑 / 预览之间切换。
//  大文件不进编辑器，直接磁盘加载预览。
//

import SwiftUI

struct WorkspaceView: View {

    @EnvironmentObject var model: AppModel

    @State private var showAI = false
    @State private var shareURL: URL?
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                if geo.size.width >= 780 {
                    HStack(spacing: 0) {
                        EditorPane()
                        Rectangle().fill(Color.secondary.opacity(0.18)).frame(width: 1)
                        PreviewPane()
                    }
                } else {
                    CompactPane()
                }
            }
            .navigationTitle(model.currentName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        model.run()
                    } label: {
                        Label("运行", systemImage: "play.fill")
                            .font(.system(size: 14, weight: .semibold))
                    }
                }

                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        if model.save() { model.showToast("已保存") }
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }

                    Button {
                        if let url = model.exportFile() {
                            shareURL = url
                            showShare = true
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            model.showConsole.toggle()
                        }
                    } label: {
                        Image(systemName: model.showConsole ? "terminal.fill" : "terminal")
                    }

                    Button {
                        model.aiError = nil
                        showAI = true
                    } label: {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color(red: 0.36, green: 0.31, blue: 0.92))
                    }
                }
            }
            .sheet(isPresented: $showAI) {
                AIAssistantView()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showShare) {
                if let url = shareURL {
                    ShareSheet(items: [url])
                }
            }
        }
    }
}

// MARK: - 窄屏：编辑 / 预览 切换

private struct CompactPane: View {

    @EnvironmentObject var model: AppModel
    @State private var page: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $page) {
                Text("编辑").tag(0)
                Text("预览").tag(1)
                Text("控制台 \(model.logs.count)").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            if page == 0 {
                EditorPane()
            } else if page == 1 {
                PreviewPane()
            } else {
                ConsolePanel(fullHeight: true)
            }
        }
    }
}

// MARK: - 编辑器

struct EditorPane: View {

    @EnvironmentObject var model: AppModel

    private let snippets: [(title: String, code: String)] = [
        ("<div>", "<div class=\"box\">内容</div>\n"),
        ("<style>", "<style>\n  .box {\n    padding: 16px;\n    border-radius: 16px;\n    background: #f3f4f8;\n  }\n</style>\n"),
        ("<script>", "<script>\n  console.log('hello');\n</script>\n"),
        ("按钮", "<button onclick=\"alert('点到了')\">点我</button>\n"),
        ("flex 布局", "<div style=\"display:flex;gap:12px;flex-wrap:wrap\">\n  <div>1</div>\n  <div>2</div>\n</div>\n"),
        ("动画", "<style>\n  @keyframes float {\n    0%,100% { transform: translateY(0); }\n    50% { transform: translateY(-8px); }\n  }\n</style>\n")
    ]

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            if model.isLargeFile {
                largeFileNotice
            } else {
                TextEditor(text: $model.code)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(Color(red: 0.90, green: 0.93, blue: 0.98))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 8)
                    .background(Color(red: 0.08, green: 0.09, blue: 0.13))
                snippetBar
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Text(model.currentName + ".html")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
            Spacer()
            Text("实时预览")
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.8, green: 0.84, blue: 0.95))
            Toggle("", isOn: $model.autoRun)
                .toggleStyle(.switch)
                .labelsHidden()
                .scaleEffect(0.75)
                .disabled(model.isLargeFile)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(red: 0.10, green: 0.11, blue: 0.15))
    }

    private var largeFileNotice: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "doc.zipper")
                .font(.system(size: 36))
                .foregroundStyle(Color(red: 0.65, green: 0.70, blue: 0.95))
            Text("大文件预览模式")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(red: 0.92, green: 0.94, blue: 1.0))
            Text("\(model.currentName).html · \(model.largeFileSize / 1024) KB")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color(red: 0.6, green: 0.65, blue: 0.78))
            Text("这个文件太大，没有载入编辑器，右边可以直接预览。\n要改内容，把它拷到「文件」App 里改，回到这里会自动重新读盘。")
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.6, green: 0.65, blue: 0.78))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button {
                model.loadLargeIntoEditor()
            } label: {
                Text("试试载入编辑器（仅 3MB 以内）")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color(red: 0.36, green: 0.31, blue: 0.92)))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.08, green: 0.09, blue: 0.13))
    }

    private var snippetBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(snippets, id: \.title) { item in
                    Button {
                        model.code += item.code
                    } label: {
                        Text(item.title)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color(red: 0.82, green: 0.85, blue: 0.95))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color(red: 0.16, green: 0.18, blue: 0.24)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(red: 0.08, green: 0.09, blue: 0.13))
    }
}

// MARK: - 预览

struct PreviewPane: View {

    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack(alignment: .bottom) {
            if model.isLargeFile, let fileURL = model.previewFileURL {
                HTMLFileWebView(url: fileURL, token: model.previewToken) { level, text in
                    model.appendLog(level: level, text: text)
                }
                .background(Color.white)
            } else {
                HTMLWebView(html: model.previewHTML, token: model.previewToken) { level, text in
                    model.appendLog(level: level, text: text)
                }
                .background(Color.white)
            }

            if model.showConsole && model.tab == 0 {
                ConsolePanel(fullHeight: false)
                    .frame(height: 150)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

struct ConsolePanel: View {

    @EnvironmentObject var model: AppModel
    var fullHeight: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("控制台")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(model.logs.count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("清空") { model.clearLogs() }
                    .font(.system(size: 12))
                if !fullHeight {
                    Button("收起") {
                        withAnimation(.easeInOut(duration: 0.2)) { model.showConsole = false }
                    }
                    .font(.system(size: 12))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(red: 0.12, green: 0.13, blue: 0.17))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if model.logs.isEmpty {
                            Text("这里会显示 console.log 和 JS 报错")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.top, 8)
                        }
                        ForEach(model.logs) { line in
                            Text(line.text)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(color(for: line.level))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .onChange(of: model.logs.count) { _, _ in
                    if let last = model.logs.last {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            .background(Color(red: 0.08, green: 0.09, blue: 0.12))
        }
    }

    private func color(for level: String) -> Color {
        switch level {
        case "error": return Color(red: 1.0, green: 0.45, blue: 0.45)
        case "warn": return Color(red: 1.0, green: 0.80, blue: 0.40)
        case "system": return Color(red: 0.55, green: 0.75, blue: 1.0)
        default: return Color(red: 0.85, green: 0.90, blue: 0.95)
        }
    }
}
