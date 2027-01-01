//
//  HTMLWebView.swift
//  HtmlLab
//
//  WKWebView 包装：
//  - HTMLWebView：加载 HTML 字符串（编辑器里的小文件）
//  - HTMLFileWebView：直接从磁盘加载大文件（不进内存、不进 TextEditor）
//  两者都把 console / JS 报错转发回原生控制台。
//

import SwiftUI
import WebKit

private let logHookScript = """
(function () {
  function stringify(v) {
    try {
      if (typeof v === 'string') return v;
      if (v instanceof Error) return v.message;
      return JSON.stringify(v);
    } catch (e) { return String(v); }
  }
  function post(level, args) {
    try {
      var parts = [];
      for (var i = 0; i < args.length; i++) { parts.push(stringify(args[i])); }
      window.webkit.messageHandlers.log.postMessage({ level: level, text: parts.join(' ') });
    } catch (e) {}
  }
  ['log', 'info', 'warn', 'error'].forEach(function (level) {
    var original = console[level];
    console[level] = function () {
      post(level, arguments);
      if (original) { original.apply(console, arguments); }
    };
  });
  window.addEventListener('error', function (e) {
    post('error', [e.message + '  (line ' + e.lineno + ')']);
  });
  window.addEventListener('unhandledrejection', function (e) {
    post('error', ['Unhandled promise: ' + stringify(e.reason)]);
  });
  window.addEventListener('load', function () {
    post('system', ['页面加载完成']);
  });
})();
"""

private func makeConfiguredWebView(coordinator: WKScriptMessageHandler) -> WKWebView {
    let config = WKWebViewConfiguration()
    let controller = WKUserContentController()
    let script = WKUserScript(source: logHookScript,
                              injectionTime: .atDocumentStart,
                              forMainFrameOnly: false)
    controller.addUserScript(script)
    controller.add(coordinator, name: "log")
    config.userContentController = controller
    config.allowsInlineMediaPlayback = true
    config.mediaTypesRequiringUserActionForPlayback = []

    let webView = WKWebView(frame: .zero, configuration: config)
    webView.isOpaque = false
    webView.backgroundColor = .white
    webView.scrollView.keyboardDismissMode = .interactive
    if #available(iOS 16.4, *) {
        webView.isInspectable = true
    }
    return webView
}

struct HTMLWebView: UIViewRepresentable {

    let html: String
    let token: Int
    let onLog: (String, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onLog: onLog)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = makeConfiguredWebView(coordinator: context.coordinator)
        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let key = "\(token)"
        guard context.coordinator.lastKey != key else { return }
        context.coordinator.lastKey = key
        webView.loadHTMLString(html, baseURL: nil)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {

        let onLog: (String, String) -> Void
        var lastKey: String = ""

        init(onLog: @escaping (String, String) -> Void) {
            self.onLog = onLog
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            let level = (body["level"] as? String) ?? "log"
            let text = (body["text"] as? String) ?? ""
            DispatchQueue.main.async { [weak self] in
                self?.onLog(level, text)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { [weak self] in
                self?.onLog("error", error.localizedDescription)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { [weak self] in
                self?.onLog("error", error.localizedDescription)
            }
        }
    }
}

/// 从磁盘直接加载文件（大文件用）
struct HTMLFileWebView: UIViewRepresentable {

    let url: URL
    let token: Int
    let onLog: (String, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onLog: onLog)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = makeConfiguredWebView(coordinator: context.coordinator)
        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let key = "\(token)-\(url.path)"
        guard context.coordinator.lastKey != key else { return }
        context.coordinator.lastKey = key
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {

        let onLog: (String, String) -> Void
        var lastKey: String = ""

        init(onLog: @escaping (String, String) -> Void) {
            self.onLog = onLog
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            let level = (body["level"] as? String) ?? "log"
            let text = (body["text"] as? String) ?? ""
            DispatchQueue.main.async { [weak self] in
                self?.onLog(level, text)
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { [weak self] in
                self?.onLog("error", error.localizedDescription)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { [weak self] in
                self?.onLog("error", error.localizedDescription)
            }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {

    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
