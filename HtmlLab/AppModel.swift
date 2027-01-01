//
//  AppModel.swift
//  HtmlLab
//
//  状态中枢：文件读写、自动预览、控制台日志、DeepSeek 调用、设置。
//

import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct HTMLFile: Identifiable, Hashable {
    var name: String
    var updatedAt: Date
    var size: Int

    var id: String { name }
}

struct ConsoleLine: Identifiable, Hashable {
    let id = UUID()
    let level: String
    let text: String
    let date: Date
}

enum SettingsKey {
    static let apiKey = "deepseek_api_key"
    static let baseURL = "deepseek_base_url"
    static let model = "deepseek_model"
    static let defaultBaseURL = "https://api.deepseek.com"
    static let defaultModel = "deepseek-chat"
}

final class AppModel: ObservableObject {

    @Published var tab: Int = 0
    @Published var toast: String?
    @Published var isImporting: Bool = false

    @Published var files: [HTMLFile] = []
    @Published var currentName: String = "未命名"
    @Published var code: String = Templates.blank {
        didSet {
            if autoRun, code != oldValue, code.utf8.count < 400_000 { scheduleRun() }
        }
    }
    @Published var previewHTML: String = Templates.blank
    @Published var previewToken: Int = 0
    @Published var previewFileURL: URL?
    @Published var isLargeFile: Bool = false
    @Published var largeFileSize: Int = 0
    @Published var autoRun: Bool = true
    @Published var logs: [ConsoleLine] = []
    @Published var showConsole: Bool = false
    @Published var readOnly: Bool = false

    @Published var aiPrompt: String = ""
    @Published var aiBusy: Bool = false
    @Published var aiResult: String = ""
    @Published var aiError: String?

    @Published var apiKey: String
    @Published var baseURL: String
    @Published var modelName: String

    private var runWork: DispatchWorkItem?
    private var toastWork: DispatchWorkItem?
    private let fm = FileManager.default

    /// 超过这个大小就不往编辑器里塞，直接走磁盘预览
    private let largeThreshold = 600_000

    init() {
        apiKey = KeychainStore.load(key: SettingsKey.apiKey) ?? ""
        baseURL = UserDefaults.standard.string(forKey: SettingsKey.baseURL) ?? SettingsKey.defaultBaseURL
        modelName = UserDefaults.standard.string(forKey: SettingsKey.model) ?? SettingsKey.defaultModel

        reloadFiles()
        if let first = files.first {
            open(name: first.name)
        } else {
            previewHTML = code
        }

        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                               object: nil,
                                               queue: .main) { [weak self] _ in
            self?.reloadFiles()
        }
    }

    // MARK: - 路径

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    func url(for name: String) -> URL {
        documentsURL.appendingPathComponent(name + ".html")
    }

    // MARK: - 文件列表

    func reloadFiles() {
        let urls = (try? fm.contentsOfDirectory(at: documentsURL,
                                                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                                                options: [.skipsHiddenFiles])) ?? []
        var list: [HTMLFile] = []
        for url in urls where url.pathExtension.lowercased() == "html" || url.pathExtension.lowercased() == "htm" {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let name = url.deletingPathExtension().lastPathComponent
            list.append(HTMLFile(name: name,
                                 updatedAt: values?.contentModificationDate ?? Date(),
                                 size: values?.fileSize ?? 0))
        }
        files = list.sorted { $0.updatedAt > $1.updatedAt }
    }

    func uniqueName(_ base: String) -> String {
        let clean = base.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名" : base.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidate = clean
        var i = 2
        while fm.fileExists(atPath: url(for: candidate).path) {
            candidate = "\(clean) \(i)"
            i += 1
        }
        return candidate
    }

    // MARK: - 打开 / 保存 / 新建 / 删除

    func open(name: String) {
        let fileURL = url(for: name)
        let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        runWork?.cancel()
        currentName = name
        logs = []

        if size > largeThreshold {
            isLargeFile = true
            largeFileSize = size
            readOnly = true
            autoRun = false
            previewHTML = ""
            previewFileURL = fileURL
            code = ""
            previewToken += 1
            showToast("大文件：纯预览模式（\(size / 1024) KB）")
            return
        }

        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else {
            showToast("读取失败")
            return
        }
        isLargeFile = false
        largeFileSize = size
        readOnly = false
        previewFileURL = nil
        code = text
        run()
    }

    func loadLargeIntoEditor() {
        if largeFileSize > 3_000_000 {
            showToast("文件太大，编辑器装不下，建议在「文件」App 里改")
            return
        }
        guard let text = try? String(contentsOf: url(for: currentName), encoding: .utf8) else { return }
        isLargeFile = false
        readOnly = false
        autoRun = false
        code = text
        run()
    }

    @discardableResult
    func save() -> Bool {
        if isLargeFile {
            showToast("大文件是只读预览，不会覆盖")
            return false
        }
        do {
            try code.write(to: url(for: currentName), atomically: true, encoding: .utf8)
            reloadFiles()
            return true
        } catch {
            showToast("保存失败：\(error.localizedDescription)")
            return false
        }
    }

    func newFile(name: String, content: String) {
        let n = uniqueName(name)
        do {
            try content.write(to: url(for: n), atomically: true, encoding: .utf8)
            reloadFiles()
            currentName = n
            isLargeFile = false
            readOnly = false
            previewFileURL = nil
            code = content
            logs = []
            run()
            tab = 0
            showToast("已新建「\(n)」")
        } catch {
            showToast("新建失败")
        }
    }

    func delete(name: String) {
        try? fm.removeItem(at: url(for: name))
        reloadFiles()
        if currentName == name {
            if let first = files.first {
                open(name: first.name)
            } else {
                currentName = "未命名"
                isLargeFile = false
                readOnly = false
                previewFileURL = nil
                code = Templates.blank
                previewHTML = code
                previewToken += 1
            }
        }
        showToast("已删除")
    }

    func rename(from old: String, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != old else { return }
        let target = uniqueName(trimmed)
        do {
            try fm.moveItem(at: url(for: old), to: url(for: target))
            reloadFiles()
            if currentName == old {
                currentName = target
                if isLargeFile { previewFileURL = url(for: target) }
            }
            showToast("已重命名为「\(target)」")
        } catch {
            showToast("重命名失败")
        }
    }

    func duplicate(name: String) {
        let n = uniqueName(name + " 副本")
        do {
            try fm.copyItem(at: url(for: name), to: url(for: n))
        } catch {
            showToast("复制失败")
            return
        }
        reloadFiles()
        showToast("已复制为「\(n)」")
    }

    // MARK: - 导入 / 导出

    func importURL(_ source: URL) {
        guard !isImporting else { return }
        isImporting = true
        showToast("开始导入 \(source.lastPathComponent)…")

        let scoped = source.startAccessingSecurityScopedResource()
        let raw = source.deletingPathExtension().lastPathComponent
        let target = url(for: uniqueName(raw))

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            defer { if scoped { source.stopAccessingSecurityScopedResource() } }

            var result = ""
            do {
                let data = try Data(contentsOf: source, options: .mappedIfSafe)
                if data.isEmpty {
                    result = "文件是空的"
                } else if data.count > 120 * 1024 * 1024 {
                    result = "文件超过 120MB"
                } else {
                    try data.write(to: target, options: .atomic)
                }
            } catch {
                result = error.localizedDescription
            }

            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isImporting = false
                if result.isEmpty {
                    self.reloadFiles()
                    let n = target.deletingPathExtension().lastPathComponent
                    self.open(name: n)
                    self.tab = 0
                } else {
                    self.showToast("导入失败：\(result)")
                }
            }
        }
    }

    func handleIncoming(url: URL) {
        if url.isFileURL {
            importURL(url)
        } else if url.scheme == "htmllab" {
            open(name: currentName)
        }
    }

    func exportFile(named name: String? = nil) -> URL? {
        let dir = fm.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let out = dir.appendingPathComponent((name ?? currentName) + ".html")

        if let name = name {
            try? fm.removeItem(at: out)
            do {
                try fm.copyItem(at: url(for: name), to: out)
                return out
            } catch {
                showToast("导出失败")
                return nil
            }
        }

        if isLargeFile {
            showToast("大文件预览模式，不需要导出")
            return nil
        }

        do {
            try code.write(to: out, atomically: true, encoding: .utf8)
            return out
        } catch {
            showToast("导出失败")
            return nil
        }
    }

    // MARK: - 页面内的下载（a[download] / blob / data）

    func saveDownloadedFile(suggestedName: String, data: Data) {
        let ns = suggestedName as NSString
        var base = ns.deletingPathExtension
        var ext = ns.pathExtension
        if base.isEmpty { base = "下载文件" }
        if ext.isEmpty { ext = "html" }
        if base.count > 80 { base = String(base.prefix(80)) }
        if ext.count > 12 { ext = "html" }

        var candidate = base
        var i = 2
        while fm.fileExists(atPath: documentsURL.appendingPathComponent(candidate + "." + ext).path) {
            candidate = "\(base) \(i)"
            i += 1
        }
        let target = documentsURL.appendingPathComponent(candidate + "." + ext)
        do {
            try data.write(to: target, options: .atomic)
            reloadFiles()
            showToast("已下载 \(candidate).\(ext) → 「文件」App › 我的 iPad › HTML 工坊")
        } catch {
            showToast("下载失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 实时预览

    func run() {
        if isLargeFile {
            previewToken += 1
            return
        }
        previewHTML = code
        previewToken += 1
    }

    func scheduleRun() {
        runWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.run() }
        runWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func appendLog(level: String, text: String) {
        if logs.count > 200 { logs.removeFirst(50) }
        logs.append(ConsoleLine(level: level, text: text, date: Date()))
    }

    func clearLogs() {
        logs.removeAll()
    }

    // MARK: - DeepSeek

    func askAI(instruction: String, useCurrentCode: Bool) {
        let prompt = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }

        if apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
            aiError = "请先到「设置」里填 DeepSeek API Key"
            return
        }

        aiBusy = true
        aiError = nil
        aiResult = ""

        let userText: String
        if useCurrentCode {
            userText = "请修改下面这个现有页面，保持原有风格，只做我要求的改动。\n\n现有代码：\n```html\n\(code)\n```\n\n我的要求：\(prompt)"
        } else {
            userText = "请从零写一个完整、可以直接运行的 HTML 页面。\n\n要求：\(prompt)"
        }

        let messages: [DeepSeekMessage] = [
            DeepSeekMessage(role: "system", content: DeepSeekService.systemPrompt),
            DeepSeekMessage(role: "user", content: userText)
        ]
        let key = apiKey
        let base = baseURL
        let model = modelName

        Task {
            do {
                let raw = try await DeepSeekService.chat(messages: messages, apiKey: key, baseURL: base, model: model)
                let html = DeepSeekService.cleanHTML(raw)
                DispatchQueue.main.async {
                    self.aiResult = html
                    self.aiBusy = false
                }
            } catch {
                let msg = (error as? DeepSeekError)?.text ?? error.localizedDescription
                DispatchQueue.main.async {
                    self.aiError = msg
                    self.aiBusy = false
                }
            }
        }
    }

    func applyAIResult(asNewFile: Bool) {
        guard !aiResult.isEmpty else { return }
        if asNewFile {
            newFile(name: "AI 生成", content: aiResult)
        } else {
            isLargeFile = false
            previewFileURL = nil
            readOnly = false
            code = aiResult
            run()
            save()
            tab = 0
            showToast("已应用到编辑器")
        }
    }

    // MARK: - 设置

    func saveSettings() {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = trimmedKey
        KeychainStore.save(key: SettingsKey.apiKey, value: trimmedKey)

        let b = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        baseURL = b.isEmpty ? SettingsKey.defaultBaseURL : b
        UserDefaults.standard.set(baseURL, forKey: SettingsKey.baseURL)

        let m = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        modelName = m.isEmpty ? SettingsKey.defaultModel : m
        UserDefaults.standard.set(modelName, forKey: SettingsKey.model)

        showToast("设置已保存")
    }

    // MARK: - 提示

    func showToast(_ text: String) {
        toast = text
        toastWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: work)
    }
}
