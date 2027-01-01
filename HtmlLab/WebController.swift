//
//  WebController.swift
//  HtmlLab
//
//  控制预览 WebView 的前进 / 后退 / 刷新 / 标题，供界面的导航栏绑定。
//

import Foundation
import WebKit

final class WebController: ObservableObject {

    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var title: String = ""

    weak var webView: WKWebView?

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }
}
