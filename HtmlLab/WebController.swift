//
//  WebController.swift
//  HtmlLab
//
//  预览浏览器的控制中心：前进/后退/刷新状态，以及「全屏预览」。
//  全屏时把同一个 WKWebView 搬到独立窗口里（状态不丢），退出时再装回原位。
//

import SwiftUI
import UIKit
import WebKit
import Combine

final class WebController: ObservableObject {

    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var title: String = ""
    @Published var isFullScreen: Bool = false

    weak var webView: WKWebView?
    weak var hostView: UIView?

    private var overlayWindow: UIWindow?
    private var overlayVC: FullScreenViewController?

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func reload() {
        if let wv = webView, wv.url == nil && !wv.isLoading {
            // loadHTMLString 没有 url，reload 在部分系统上无效果，交给外部重新加载
            wv.reload()
        } else {
            webView?.reload()
        }
    }

    // MARK: - 全屏预览

    func enterFullScreen() {
        guard !isFullScreen, let webView = webView else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return }

        let vc = FullScreenViewController(controller: self)
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.backgroundColor = .systemBackground
        window.rootViewController = vc
        window.isHidden = false

        overlayWindow = window
        overlayVC = vc

        hostView?.backgroundColor = .white
        webView.removeFromSuperview()
        vc.adopt(webView)

        isFullScreen = true
    }

    func exitFullScreen() {
        guard isFullScreen else { return }
        isFullScreen = false

        if let vc = overlayVC, let webView = vc.release() {
            vc.view.endEditing(true)
            if let host = hostView {
                webView.removeFromSuperview()
                webView.frame = host.bounds
                webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                host.addSubview(webView)
            }
        }

        overlayWindow?.isHidden = true
        overlayWindow = nil
        overlayVC = nil
    }
}

// MARK: - 全屏覆盖窗口的控制器

final class FullScreenViewController: UIViewController {

    private let controller: WebController
    private var adoptedWebView: WKWebView?

    private let bar = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let titleLabel = UILabel()
    private let backButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)
    private let reloadButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)

    private var bag: Set<AnyCancellable> = []

    init(controller: WebController) {
        self.controller = controller
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var prefersStatusBarHidden: Bool { false }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)

        let buttons: [(UIButton, String, String, Selector)] = [
            (backButton, "chevron.left", "后退", #selector(tapBack)),
            (forwardButton, "chevron.right", "前进", #selector(tapForward)),
            (reloadButton, "arrow.clockwise", "刷新", #selector(tapReload))
        ]
        for (button, symbol, access, action) in buttons {
            button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
            button.accessibilityLabel = access
            button.addTarget(self, action: action, for: .touchUpInside)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: 40).isActive = true
        }

        closeButton.setTitle("退出全屏", for: .normal)
        closeButton.setImage(UIImage(systemName: "arrow.down.right.and.arrow.up.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)), for: .normal)
        closeButton.tintColor = .white
        closeButton.backgroundColor = UIColor(red: 0.36, green: 0.31, blue: 0.92, alpha: 1)
        closeButton.layer.cornerRadius = 15
        closeButton.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        closeButton.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        closeButton.addTarget(self, action: #selector(tapClose), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [backButton, forwardButton, reloadButton, titleLabel, closeButton])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        bar.contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 52),

            stack.leadingAnchor.constraint(equalTo: bar.contentView.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: bar.contentView.trailingAnchor, constant: -14),
            stack.bottomAnchor.constraint(equalTo: bar.contentView.bottomAnchor, constant: -8),
            stack.heightAnchor.constraint(equalToConstant: 38)
        ])

        controller.$canGoBack
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.backButton.isEnabled = value; self?.backButton.alpha = value ? 1 : 0.3 }
            .store(in: &bag)
        controller.$canGoForward
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.forwardButton.isEnabled = value; self?.forwardButton.alpha = value ? 1 : 0.3 }
            .store(in: &bag)
        controller.$isLoading
            .receive(on: RunLoop.main)
            .sink { [weak self] loading in
                let symbol = loading ? "xmark" : "arrow.clockwise"
                self?.reloadButton.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)), for: .normal)
            }
            .store(in: &bag)
        controller.$title
            .receive(on: RunLoop.main)
            .sink { [weak self] title in self?.titleLabel.text = title.isEmpty ? "预览" : title }
            .store(in: &bag)
    }

    func adopt(_ webView: WKWebView) {
        adoptedWebView = webView
        webView.removeFromSuperview()
        view.insertSubview(webView, belowSubview: bar)
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    func release() -> WKWebView? {
        let wv = adoptedWebView
        adoptedWebView = nil
        return wv
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let wv = adoptedWebView, wv.superview === view else { return }
        let top = bar.frame.maxY
        let frame = CGRect(x: 0, y: top, width: view.bounds.width, height: view.bounds.height - top)
        if wv.frame != frame { wv.frame = frame }
    }

    @objc private func tapBack() {
        controller.goBack()
    }

    @objc private func tapForward() {
        controller.goForward()
    }

    @objc private func tapReload() {
        if let wv = adoptedWebView, wv.isLoading {
            wv.stopLoading()
        } else {
            controller.reload()
        }
    }

    @objc private func tapClose() {
        controller.exitFullScreen()
    }
}
