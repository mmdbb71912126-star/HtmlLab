//
//  SettingsView.swift
//  HtmlLab
//

import SwiftUI

struct SettingsView: View {

    @EnvironmentObject var model: AppModel
    @State private var showKey = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if showKey {
                        TextField("sk-…", text: $model.apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("sk-…", text: $model.apiKey)
                    }
                    Toggle("显示明文", isOn: $showKey)
                } header: {
                    Text("DeepSeek API Key")
                } footer: {
                    Text("Key 保存在钥匙串，不写进偏好设置。去 platform.deepseek.com 申请。")
                }

                Section("接口") {
                    TextField("Base URL", text: $model.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("模型", text: $model.modelName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section {
                    Button {
                        model.saveSettings()
                    } label: {
                        Text("保存设置")
                            .fontWeight(.semibold)
                    }
                }

                Section {
                    HStack {
                        Text("存储位置")
                        Spacer()
                        Text("「文件」App › 我的 iPad › HTML 工坊")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("当前页面数")
                        Spacer()
                        Text("\(model.files.count)")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("文件")
                } footer: {
                    Text("所有页面都是普通的 .html 文件，可以直接在「文件」App 里拷进拷出。")
                }

                Section("关于") {
                    HStack {
                        Text("HTML 工坊")
                        Spacer()
                        Text("1.0")
                            .foregroundStyle(.secondary)
                    }
                    Text("写 HTML、实时预览、看控制台日志、让 DeepSeek 帮你生成和修改，还能导出分享。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
        }
    }
}
