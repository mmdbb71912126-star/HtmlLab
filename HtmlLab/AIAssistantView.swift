//
//  AIAssistantView.swift
//  HtmlLab
//
//  DeepSeek 助手：描述需求，直接生成 / 修改当前 HTML。
//

import SwiftUI

struct AIAssistantView: View {

    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var useCurrentCode = true

    private let ideas = [
        "做一个番茄钟，25 分钟专注 / 5 分钟休息，圆环倒计时",
        "做一个待办清单，可以添加、勾选、删除，数据存在 localStorage",
        "做一个记账小页面，输入金额和分类，自动算总和并画饼图",
        "做一个天气卡片风格的落地页，玻璃拟态，带动效"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("模式", selection: $useCurrentCode) {
                        Text("修改当前代码").tag(true)
                        Text("生成新页面").tag(false)
                    }
                    .pickerStyle(.segmented)

                    TextField("想做什么页面？比如：一个极简的倒数日页面", text: $model.aiPrompt, axis: .vertical)
                        .lineLimit(2...5)

                    Button {
                        model.askAI(instruction: model.aiPrompt, useCurrentCode: useCurrentCode)
                    } label: {
                        HStack {
                            Image(systemName: "sparkles")
                            Text(model.aiBusy ? "生成中…" : "交给 DeepSeek")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(model.aiBusy || model.aiPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("跟 AI 说需求")
                } footer: {
                    Text(useCurrentCode ? "会把编辑区里的代码一起发给 DeepSeek 修改。" : "会生成一个全新的单文件 HTML 页面。")
                }

                Section("试试这些") {
                    ForEach(ideas, id: \.self) { idea in
                        Button {
                            model.aiPrompt = idea
                        } label: {
                            Text(idea)
                                .font(.system(size: 13))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }

                if model.aiBusy {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("DeepSeek 正在写代码…")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let error = model.aiError {
                    Section {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

                if !model.aiResult.isEmpty {
                    Section("生成结果") {
                        ScrollView {
                            Text(model.aiResult)
                                .font(.system(size: 11, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxHeight: 240)
                    }

                    Section {
                        Button {
                            model.applyAIResult(asNewFile: false)
                            dismiss()
                        } label: {
                            Label("应用到编辑器并预览", systemImage: "checkmark.circle.fill")
                                .fontWeight(.semibold)
                        }

                        Button {
                            model.applyAIResult(asNewFile: true)
                            dismiss()
                        } label: {
                            Label("另存为新文件", systemImage: "doc.badge.plus")
                        }
                    }
                }
            }
            .navigationTitle("DeepSeek 助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
