import SwiftUI
import WebKit

struct ValentineMarkdownPreviewView: View {
    let markdown: String
    let documentTitle: String
    let sourceFileURL: URL?
    var scrollProgress: Double = 0
    var onScrollProgressChanged: ((Double) -> Void)? = nil
    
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
        ValentineWebViewRepresentable(
            html: renderedHTML,
            initialScrollProgress: scrollProgress,
            onScrollProgressChanged: onScrollProgressChanged
        )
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
        case .valentine:
            themeOverrideCSS = """
                <style>
                  :root {
                    --accent: #D92E29;
                    --text: #1B1A18;
                    --secondary: #69655F;
                    --border: rgba(217, 46, 41, 0.28);
                    --surface: rgba(217, 46, 41, 0.065);
                  }
                  body { background: #F7F3E8; padding-top: 72px; }
                  mark { background: rgba(217, 46, 41, 0.14); color: #D92E29; }
                  code { background: rgba(217, 46, 41, 0.08); }
                  th { background: rgba(217, 46, 41, 0.08); }
                  tbody tr:nth-child(even) { background: rgba(27, 26, 24, 0.025); }
                </style>
                """
            
        case .macintosh1984:
            themeOverrideCSS = """
                <style>
                  :root {
                    --accent: #000000;
                    --text: #000000;
                    --secondary: #595959;
                    --border: rgba(0, 0, 0, 0.35);
                    --surface: rgba(0, 0, 0, 0.05);
                  }
                  body { background: #FFFFFF; padding-top: 72px; }
                  mark { background: #000000; color: #FFFFFF; border-radius: 0; }
                  code { background: rgba(0, 0, 0, 0.07); border-radius: 0; }
                  pre { border-radius: 0; }
                  th { background: rgba(0, 0, 0, 0.08); }
                  tbody tr:nth-child(even) { background: rgba(0, 0, 0, 0.03); }
                </style>
                """
            
        case .dosBlue:
            themeOverrideCSS = """
                <style>
                  :root {
                    --accent: #55FFFF;
                    --text: #FFFFFF;
                    --secondary: #AAAAAA;
                    --border: rgba(85, 255, 255, 0.35);
                    --surface: rgba(0, 0, 0, 0.24);
                  }
                  body { background: #0000AA; padding-top: 72px; }
                  mark { background: #FFFF55; color: #1E1E1E; border-radius: 0; }
                  code { background: rgba(0, 0, 0, 0.28); border-radius: 0; }
                  pre { border-radius: 0; }
                  th { background: rgba(85, 255, 255, 0.16); }
                  tbody tr:nth-child(even) { background: rgba(0, 0, 0, 0.18); }
                </style>
                """
            
        case .wordStar:
            themeOverrideCSS = """
                <style>
                  :root {
                    --accent: #FFFFFF;
                    --text: #AAAAAA;
                    --secondary: #787878;
                    --border: rgba(170, 170, 170, 0.35);
                    --surface: rgba(255, 255, 255, 0.08);
                  }
                  body { background: #000000; padding-top: 72px; }
                  mark { background: #DCDCDC; color: #000000; border-radius: 0; }
                  code { background: rgba(255, 255, 255, 0.10); border-radius: 0; }
                  pre { border-radius: 0; }
                  th { background: rgba(255, 255, 255, 0.12); }
                  tbody tr:nth-child(even) { background: rgba(255, 255, 255, 0.04); }
                </style>
                """
            
        case .greenPhosphor:
            themeOverrideCSS = """
                <style>
                  :root {
                    --accent: #80FF9E;
                    --text: #33FF66;
                    --secondary: #25B84A;
                    --border: rgba(51, 255, 102, 0.34);
                    --surface: rgba(51, 255, 102, 0.09);
                  }
                  body { background: #050C06; padding-top: 72px; }
                  mark { background: #33FF66; color: #050C06; border-radius: 0; }
                  code { background: rgba(51, 255, 102, 0.12); border-radius: 0; }
                  pre { border-radius: 0; }
                  th { background: rgba(51, 255, 102, 0.14); }
                  tbody tr:nth-child(even) { background: rgba(51, 255, 102, 0.05); }
                </style>
                """
            
        case .amberTerminal:
            themeOverrideCSS = """
                <style>
                  :root {
                    --accent: #FFD24D;
                    --text: #FFB000;
                    --secondary: #BD8000;
                    --border: rgba(255, 176, 0, 0.34);
                    --surface: rgba(255, 176, 0, 0.09);
                  }
                  body { background: #0F0902; padding-top: 72px; }
                  mark { background: #FFB000; color: #0F0902; border-radius: 0; }
                  code { background: rgba(255, 176, 0, 0.12); border-radius: 0; }
                  pre { border-radius: 0; }
                  th { background: rgba(255, 176, 0, 0.14); }
                  tbody tr:nth-child(even) { background: rgba(255, 176, 0, 0.05); }
                </style>
                """
            
        case .system:
            themeOverrideCSS = """
                <style>
                  body { padding-top: 72px; }
                  @media (prefers-color-scheme: dark) {
                    :root {
                      --accent: #8E8E93;
                      --text: #E8E8E6;
                      --secondary: #999999;
                      --border: rgba(255, 255, 255, 0.16);
                      --surface: rgba(255, 255, 255, 0.07);
                    }
                    body { background: #1E1E20; }
                    mark { background: rgba(250, 217, 46, 0.28); color: var(--text); }
                    code { background: rgba(255, 255, 255, 0.09); }
                    th { background: rgba(255, 255, 255, 0.06); }
                    tbody tr:nth-child(even) { background: rgba(255, 255, 255, 0.025); }
                  }
                </style>
                """
        }
        
        return baseHTML.replacingOccurrences(of: "</head>", with: "\(themeOverrideCSS)\n</head>")
    }
    
    // MARK: - Wrapper AppKit WKWebView
    
    private struct ValentineWebViewRepresentable: NSViewRepresentable {
        let html: String
        let initialScrollProgress: Double
        let onScrollProgressChanged: ((Double) -> Void)?
        
        func makeCoordinator() -> Coordinator {
            Coordinator(initialScrollProgress: initialScrollProgress, onScrollProgressChanged: onScrollProgressChanged)
        }
        
        func makeNSView(context: Context) -> WKWebView {
            let userContentController = WKUserContentController()
            userContentController.add(context.coordinator, name: "valentineScroll")
            
            let scrollScriptSource = """
        (function() {
            var ticking = false;
            window.addEventListener('scroll', function() {
                if (!ticking) {
                    window.requestAnimationFrame(function() {
                        var maxScroll = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
                        var progress = Math.min(1, Math.max(0, window.scrollY / maxScroll));
                        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.valentineScroll) {
                            window.webkit.messageHandlers.valentineScroll.postMessage(progress);
                        }
                        ticking = false;
                    });
                    ticking = true;
                }
            }, { passive: true });
        })();
        """
            let userScript = WKUserScript(source: scrollScriptSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            userContentController.addUserScript(userScript)
            
            let config = WKWebViewConfiguration()
            config.userContentController = userContentController
            config.preferences.isElementFullscreenEnabled = false
            
            let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 480), configuration: config)
            webView.autoresizingMask = [.width, .height]
            webView.navigationDelegate = context.coordinator
            context.coordinator.loadInitial(html: html, into: webView)
            return webView
        }
        
        func updateNSView(_ webView: WKWebView, context: Context) {
            context.coordinator.onScrollProgressChanged = onScrollProgressChanged
            context.coordinator.update(html: html, into: webView)
        }
        
        static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: "valentineScroll")
        }
        
        final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
            private var lastLoadedHTML: String = ""
            private var hasCompletedInitialLoad = false
            private var pendingScrollFraction: Double?
            var onScrollProgressChanged: ((Double) -> Void)?
            
            init(initialScrollProgress: Double, onScrollProgressChanged: ((Double) -> Void)?) {
                self.pendingScrollFraction = min(1.0, max(0.0, initialScrollProgress))
                self.onScrollProgressChanged = onScrollProgressChanged
            }
            
            func loadInitial(html: String, into webView: WKWebView) {
                guard !html.isEmpty else { return }
                lastLoadedHTML = html
                hasCompletedInitialLoad = false
                webView.loadHTMLString(html, baseURL: nil)
            }
            
            func update(html: String, into webView: WKWebView) {
                guard !html.isEmpty, html != lastLoadedHTML else { return }
                lastLoadedHTML = html
                
                guard hasCompletedInitialLoad else {
                    webView.loadHTMLString(html, baseURL: nil)
                    return
                }
                
                let js = "var maxS = Math.max(1, document.documentElement.scrollHeight - window.innerHeight); window.scrollY / maxS;"
                webView.evaluateJavaScript(js) { [weak self, weak webView] result, _ in
                    guard let self, let webView else { return }
                    if let fraction = (result as? NSNumber)?.doubleValue {
                        self.pendingScrollFraction = min(1.0, max(0.0, fraction))
                    }
                    webView.loadHTMLString(html, baseURL: nil)
                }
            }
            
            func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
                guard message.name == "valentineScroll",
                      let fraction = (message.body as? NSNumber)?.doubleValue else { return }
                onScrollProgressChanged?(min(1.0, max(0.0, fraction)))
            }
            
            func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
                hasCompletedInitialLoad = true
                guard let fraction = pendingScrollFraction, fraction > 0.001 else { return }
                pendingScrollFraction = nil
                let js = """
            var maxS = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
            window.scrollTo(0, maxS * \(fraction));
            """
                webView.evaluateJavaScript(js, completionHandler: nil)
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
                   let url = navigationAction.request.url,
                   let scheme = url.scheme, ["http", "https", "mailto"].contains(scheme) {
                    NSWorkspace.shared.open(url)
                    decisionHandler(.cancel)
                    return
                }
                decisionHandler(.allow)
            }
        }
    }
}
