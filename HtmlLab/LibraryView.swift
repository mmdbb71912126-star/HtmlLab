//
//  LibraryView.swift
//  HtmlLab
//
//  文件库：新建、导入、重命名、复制、导出、删除，以及内置示例模板。
//

import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {

    @EnvironmentObject var model: AppModel

    @State private var showImporter = false
    @State private var showNewAlert = false
    @State private var newName = ""
    @State private var renameTarget: HTMLFile?
    @State private var renameText = ""
    @State private var shareURL: URL?
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            List {
                if model.files.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .font(.system(size: 32))
                                .foregroundStyle(.secondary)
                            Text("还没有页面")
                                .font(.system(size: 15, weight: .semibold))
                            Text("点右上角 + 新建，或者从下面挑一个模板开始。")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                } else {
                    Section("我的页面 · \(model.files.count)") {
                        ForEach(model.files) { file in
                            fileRow(file)
                        }
                    }
                }

                Section("示例模板") {
                    ForEach(Templates.all) { template in
                        Button {
                            model.newFile(name: template.name, content: template.code)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: template.icon)
                                    .font(.system(size: 16))
                                    .foregroundStyle(Color(red: 0.36, green: 0.31, blue: 0.92))
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(template.name)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(.primary)
                                    Text(template.subtitle)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("文件")
            .overlay {
                if model.isImporting {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("正在导入大文件…")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .padding(22)
                    .background(RoundedRectangle(cornerRadius: 16).fill(.regularMaterial))
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            newName = ""
                            showNewAlert = true
                        } label: {
                            Label("新建空白页面", systemImage: "doc.badge.plus")
                        }
                        Button {
                            showImporter = true
                        } label: {
                            Label("从文件导入 HTML", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.item],
                          allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { model.importURL(url) }
                case .failure:
                    model.showToast("取消导入")
                }
            }
            .alert("新建页面", isPresented: $showNewAlert) {
                TextField("页面名称（可留空）", text: $newName)
                Button("取消", role: .cancel) {}
                Button("创建") {
                    model.newFile(name: newName, content: Templates.blank)
                }
            }
            .alert("重命名", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("页面名称", text: $renameText)
                Button("取消", role: .cancel) { renameTarget = nil }
                Button("确定") {
                    if let target = renameTarget {
                        model.rename(from: target.name, to: renameText)
                    }
                    renameTarget = nil
                }
            }
            .sheet(isPresented: $showShare) {
                if let url = shareURL {
                    ShareSheet(items: [url])
                }
            }
        }
    }

    private func fileRow(_ file: HTMLFile) -> some View {
        Button {
            model.open(name: file.name)
            model.tab = 0
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "globe")
                    .font(.system(size: 16))
                    .foregroundStyle(Color(red: 0.36, green: 0.31, blue: 0.92))
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                    Text("\(file.updatedAt.formatted(date: .abbreviated, time: .shortened)) · \(sizeText(file.size))")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if model.currentName == file.name {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.green)
                }
            }
        }
        .contextMenu {
            Button {
                renameText = file.name
                renameTarget = file
            } label: {
                Label("重命名", systemImage: "pencil")
            }
            Button {
                model.duplicate(name: file.name)
            } label: {
                Label("复制一份", systemImage: "doc.on.doc")
            }
            Button {
                if let url = model.exportFile(named: file.name) {
                    shareURL = url
                    showShare = true
                }
            } label: {
                Label("导出 / 分享", systemImage: "square.and.arrow.up")
            }
            Divider()
            Button(role: .destructive) {
                model.delete(name: file.name)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func sizeText(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024.0) }
        return String(format: "%.1f MB", Double(bytes) / 1024.0 / 1024.0)
    }
}
