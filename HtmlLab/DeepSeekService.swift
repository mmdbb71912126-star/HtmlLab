//
//  DeepSeekService.swift
//  HtmlLab
//
//  OpenAI 兼容的 /chat/completions，非流式。
//

import Foundation

struct DeepSeekMessage: Codable {
    let role: String
    let content: String
}

enum DeepSeekError: Error {
    case emptyKey
    case badURL
    case http(code: Int, body: String)
    case badResponse

    var text: String {
        switch self {
        case .emptyKey:
            return "没填 API Key"
        case .badURL:
            return "Base URL 格式不对"
        case let .http(code, body):
            var snippet = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if snippet.count > 300 { snippet = String(snippet.prefix(300)) + "…" }
            return "请求失败（\(code)）\n\(snippet)"
        case .badResponse:
            return "返回格式不对"
        }
    }
}

enum DeepSeekService {

    static let systemPrompt = """
    你是一个前端工程师，专门写可以直接在手机或 iPad 浏览器里运行的单个 HTML 文件。

    硬性要求：
    1. 只输出一个完整 HTML 文件的内容，从 <!DOCTYPE html> 开始到 </html> 结束。
    2. 所有 CSS 写在 <style> 里，所有 JS 写在 <script> 里，不引用本地文件。
    3. 可以用 CDN 库（如 Tailwind CDN、Chart.js），但必须保证断网时不白屏、有降级。
    4. 页面要在手机竖屏和 iPad 横屏都好看：必须带 viewport meta，布局用 flex/grid 响应式。
    5. 风格简洁现代：留白足、圆角、克制的配色、有 hover/按下的动效反馈，不堆花哨特效。
    6. 不要解释，不要 Markdown，只给代码。
    """

    static func chat(messages: [DeepSeekMessage],
                     apiKey: String,
                     baseURL: String,
                     model: String) async throws -> String {

        guard !apiKey.isEmpty else { throw DeepSeekError.emptyKey }

        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed + "/chat/completions") else { throw DeepSeekError.badURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "stream": false,
            "temperature": 1.0
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw DeepSeekError.http(code: http.statusCode, body: String(data: data, encoding: .utf8) ?? "")
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String
        else { throw DeepSeekError.badResponse }

        return content
    }

    /// 去掉模型偶尔加上的 ```html 围栏和前后解释
    static func cleanHTML(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if let fenceStart = text.range(of: "```") {
            if let lineEnd = text[fenceStart.upperBound...].firstIndex(of: "\n") {
                text = String(text[text.index(after: lineEnd)...])
            }
            if let closing = text.range(of: "```", options: .backwards) {
                text = String(text[text.startIndex..<closing.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let start = text.range(of: "<!DOCTYPE", options: .caseInsensitive) {
            text = String(text[start.lowerBound...])
        } else if let start = text.range(of: "<html", options: .caseInsensitive) {
            text = String(text[start.lowerBound...])
        }

        if let end = text.range(of: "</html>", options: .caseInsensitive) {
            text = String(text[text.startIndex..<end.upperBound])
        }

        return text
    }
}
