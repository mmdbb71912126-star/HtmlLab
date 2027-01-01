//
//  HTMLWebView.swift
//  HtmlLab
//
//  WKWebView 包装：
//  - HTMLWebView：加载 HTML 字符串（编辑器里的小文件）
//  - HTMLFileWebView：直接从磁盘加载大文件
//  都支持：console / JS 报错转发、a[download] 与 blob 下载接管、前进后退状态、全屏。
//

import SwiftUI
import WebKit

private let injectedScript = """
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

  // ============ 下载接管 ============
  function postDownload(name, base64, mime) {
    try {
      window.webkit.messageHandlers.download.postMessage({ name: String(name || 'download'), base64: base64, mime: String(mime || '') });
    } catch (e) {}
  }
  function blobToBase64(blob, cb) {
    var reader = new FileReader();
    reader.onloadend = function () {
      var s = String(reader.result || '');
      var i = s.indexOf(',');
      cb(i >= 0 ? s.slice(i + 1) : '');
    };
    reader.readAsDataURL(blob);
  }
  function fileName(a) {
    var n = a.getAttribute('download');
    if (n && n.length > 0) return n;
    try {
      var u = new URL(a.href, location.href);
      var last = u.pathname.split('/').pop();
      return last || 'download';
    } catch (e) { return 'download'; }
  }
  document.addEventListener('click', function (e) {
    var t = e.target;
    var a = (t && t.closest) ? t.closest('a') : null;
    if (!a) return;
    var href = a.getAttribute('href') || '';
    var hasDownload = a.hasAttribute('download');
    var isBlob = href.indexOf('blob:') === 0;
    var isData = href.indexOf('data:') === 0;
    if (!hasDownload && !isBlob && !isData) return;

    e.preventDefault();
    e.stopPropagation();

    if (isData) {
      var comma = href.indexOf(',');
      if (comma < 0) return;
      var meta = href.slice(5, comma);
      var body = href.slice(comma + 1);
      var b64 = body;
      if (meta.indexOf(';base64') < 0) {
        try { b64 = btoa(unescape(encodeURIComponent(decodeURIComponent(body)))); } catch (err) { b64 = body; }
      }
      postDownload(fileName(a), b64, meta);
      return;
    }

    fetch(a.href).then(function (r) { return r.blob(); }).then(function (b) {
      blobToBase64(b, function (b64) {
        postDownload(fileName(a), b64, b.type || '');
      });
    }).catch(function (err) {
      window.webkit.messageHandlers.log.postMessage({ level: 'error', text: '下载失败: ' + err });
    });
  }, true);
})();
"""

private func makeConfiguredWebView(coordinator: WebCoordinator) -> WKWebView {
    let config = WKWebViewConfiguration()
    let controller = WKUserContentController()
    let script = WKUserScript(source: injectedScript,
                              injectionTime: .atDocumentStart,
                              forMainFrameOnly: false)
    controller.addUserScript(script)
    controller.add(coordinator, name: "log")
    controller.add(coordinator, name: "download")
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

/// 包一层容器：全屏时把 webView 搬走，退出时再装回这个宿主视图
final class WebHostView: UIView {

    let webView: WKWebView

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        backgroundColor = .white
        webView.frame = bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(webView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class WebCoordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {

    let controller: WebController
    let onLog: (String, String) -> Void
    let onDownload: (String, Data) -> Void

    var lastKey: String = ""
    private var observations: [NSKeyValueObservation] = []

    init(controller: WebController,
         onLog: @escaping (String, String) -> Void,
         onDownload: @escaping (String, Data) -> Void) {
        self.controller = controller
        self.onLog = onLog
        self.onDownload = onDownload
    }

    func attach(_ webView: WKWebView, host: WebHostView) {
        controller.webView = webView
        controller.hostView = host
        controller.canGoBack = webView.canGoBack
        controller.canGoForward = webView.canGoForward
        controller.isLoading = webView.isLoading
        controller.title = webView.title ?? ""

        observations = [
            webView.observe(\.canGoBack, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.controller.canGoBack = wv.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.controller.canGoForward = wv.canGoForward }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.controller.isLoading = wv.isLoading }
            },
            webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async { self?.controller.title = wv.title ?? "" }
            }
        ]
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }

        if message.name == "log" {
            let level = (body["level"] as? String) ?? "log"
            let text = (body["text"] as? String) ?? ""
            DispatchQueue.main.async { [weak self] in
                self?.onLog(level, text)
            }
            return
        }

        if message.name == "download" {
            let name = (body["name"] as? String) ?? "download.html"
            let b64 = (body["base64"] as? String) ?? ""
            let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) ?? Data()
            if data.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    self?.onLog("error", "下载失败：内容为空")
                }
                return
            }
            DispatchQueue.main.async { [weak self] in
                self?.onDownload(name, data)
            }
        }
    }

    // target="_blank" 之类的也在当前视图里打开
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.targetFrame == nil, navigationAction.request.url != nil {
            webView.load(navigationAction.request)
            decisionHandler(.cancel)
        } else {
            decisionHandler(.allow)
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

struct HTMLWebView: UIViewRepresentable {

    let html: String
    let token: Int
    let controller: WebController
    let onLog: (String, String) -> Void
    let onDownload: (String, Data) -> Void

    func makeCoordinator() -> WebCoordinator {
        WebCoordinator(controller: controller, onLog: onLog, onDownload: onDownload)
    }

    func makeUIView(context: Context) -> WebHostView {
        let webView = makeConfiguredWebView(coordinator: context.coordinator)
        webView.navigationDelegate = context.coordinator
        let host = WebHostView(webView: webView)
        context.coordinator.attach(webView, host: host)
        return host
    }

    func updateUIView(_ host: WebHostView, context: Context) {
        let key = "\(token)"
        guard context.coordinator.lastKey != key else { return }
        context.coordinator.lastKey = key
        host.webView.loadHTMLString(html, baseURL: nil)
    }
}

/// 从磁盘直接加载文件（大文件用）
struct HTMLFileWebView: UIViewRepresentable {

    let url: URL
    let token: Int
    let controller: WebController
    let onLog: (String, String) -> Void
    let onDownload: (String, Data) -> Void

    func makeCoordinator() -> WebCoordinator {
        WebCoordinator(controller: controller, onLog: onLog, onDownload: onDownload)
    }

    func makeUIView(context: Context) -> WebHostView {
        let webView = makeConfiguredWebView(coordinator: context.coordinator)
        webView.navigationDelegate = context.coordinator
        let host = WebHostView(webView: webView)
        context.coordinator.attach(webView, host: host)
        return host
    }

    func updateUIView(_ host: WebHostView, context: Context) {
        let key = "\(token)-\(url.path)"
        guard context.coordinator.lastKey != key else { return }
        context.coordinator.lastKey = key
        host.webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }
}

struct ShareSheet: UIViewControllerRepresentable {

    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
