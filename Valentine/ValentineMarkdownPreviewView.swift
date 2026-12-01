import SwiftUI
import WebKit

struct ValentineMarkdownPreviewView: View {
    let markdown: String
    let documentTitle: String
    let sourceFileURL: URL?

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var debouncedMarkdown: String = ""
    @State private var debounceWorkItem: DispatchWorkItem?

    private var effectiveMarkdown: String {
        debouncedMarkdown.isEmpty ? markdown : debouncedMarkdown
    }

    private var renderedHTML: String {
        buildThemedHTML(from: effectiveMarkdown)
    }

    var body: some View {
        ValentineWebViewRepresentable(html: renderedHTML)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: typography.snapshot.backgroundColor))
            .onAppear {
                debouncedMarkdown = markdown
            }
            .onChange(of: markdown) { _, newValue in
                debounceWorkItem?.cancel()
                let workItem = DispatchWorkItem {
                    debouncedMarkdown = newValue
                }
                debounceWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
            }
            .onDisappear {
                debounceWorkItem?.cancel()
                debounceWorkItem = nil
            }
    }

    private func buildThemedHTML(from source: String) -> String {
        let baseHTML = ValentineMarkdownHTMLConverter.convert(
            markdown: source,
            documentTitle: documentTitle,
            sourceFileURL: sourceFileURL
        )

        let themeOverrideCSS: String
        switch typography.backgroundPreset {
        case .dosBlue:
            themeOverrideCSS = """
            <style>
              :root {
                --accent: #55FFFF;
                --text: #FFFFFF;
                --secondary: #BBBBFF;
                --border: rgba(85, 255, 255, 0.35);
                --surface: #000073;
              }
              body { background: #0000AA; padding-top: 72px; }
              mark { background: #FFFF55; color: #0000AA; }
              code { background: rgba(0, 0, 0, 0.28); }
            </style>
            """
        case .wordStar:
            themeOverrideCSS = """
            <style>
              :root {
                --accent: #33FF33;
                --text: #CCCCCC;
                --secondary: #888888;
                --border: rgba(204, 204, 204, 0.28);
                --surface: #141414;
              }
              body { background: #000000; padding-top: 72px; }
              mark { background: rgba(51, 255, 51, 0.22); color: #33FF33; }
              code { background: rgba(255, 255, 255, 0.08); }
            </style>
            """
        default:
            themeOverrideCSS = """
            <style>
              body { padding-top: 72px; }
            </style>
            """
        }

        return baseHTML.replacingOccurrences(of: "</head>", with: "\(themeOverrideCSS)\n</head>")
    }
}

// MARK: - Wrapper AppKit WKWebView

private struct ValentineWebViewRepresentable: NSViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.isElementFullscreenEnabled = false

        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 480), configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = context.coordinator
        context.coordinator.loadInitial(html: html, into: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(html: html, into: webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private var lastLoadedHTML: String = ""
        private var hasCompletedInitialLoad = false
        private var pendingScrollY: CGFloat?

        func loadInitial(html: String, into webView: WKWebView) {
            guard !html.isEmpty else { return }
            lastLoadedHTML = html
            hasCompletedInitialLoad = false
            pendingScrollY = nil
            webView.loadHTMLString(html, baseURL: nil)
        }

        func update(html: String, into webView: WKWebView) {
            guard !html.isEmpty, html != lastLoadedHTML else { return }
            lastLoadedHTML = html

            guard hasCompletedInitialLoad else {
                webView.loadHTMLString(html, baseURL: nil)
                return
            }

            webView.evaluateJavaScript("window.scrollY") { [weak self, weak webView] result, _ in
                guard let self, let webView else { return }
                self.pendingScrollY = (result as? NSNumber).map { CGFloat($0.doubleValue) }
                webView.loadHTMLString(html, baseURL: nil)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            hasCompletedInitialLoad = true
            guard let scrollY = pendingScrollY, scrollY > 0 else { return }
            pendingScrollY = nil
            webView.evaluateJavaScript("window.scrollTo(0, \(scrollY));", completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("[ValentinePreview] Navigation error: \(error.localizedDescription)")
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("[ValentinePreview] Provisional navigation error: \(error.localizedDescription)")
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            let htmlToReload = lastLoadedHTML
            lastLoadedHTML = ""
            hasCompletedInitialLoad = false
            if !htmlToReload.isEmpty {
                loadInitial(html: htmlToReload, into: webView)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                if url.scheme == "http" || url.scheme == "https" || url.scheme == "mailto" {
                    NSWorkspace.shared.open(url)
                    decisionHandler(.cancel)
                    return
                }
            }
            decisionHandler(.allow)
        }
    }
}
