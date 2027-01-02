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
            backgroundColor: typography.snapshot.backgroundColor,
            appearance: typography.snapshot.appearance,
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
                sourceFileURL: sourceFileURL,
                headingFontFamily: typography.headingFontFamily,
                firstLineIndentCharacters: typography.firstLineIndentCharacters
            )

            let colorSchemeCSS: String
            switch typography.themeMode {
            case .light:     colorSchemeCSS = "light"
            case .dark:      colorSchemeCSS = "dark"
            case .automatic: colorSchemeCSS = "light dark"
            }

            let explicitDarkVars = typography.themeMode == .dark ? """
                --bg: \(ValentinePalette.backgroundHexDark);
                --text: \(ValentinePalette.textHexDark);
                --secondary: \(ValentinePalette.secondaryTextHexDark);
                --accent: \(ValentinePalette.accentHexLight);
                --border: \(ValentinePalette.borderCSSDark);
                --surface: \(ValentinePalette.surfaceCSSDark);
                --code-bg: \(ValentinePalette.surfaceCSSDark);
                --table-header: \(ValentinePalette.tableHeaderCSSDark);
                --table-even: \(ValentinePalette.tableEvenRowCSSDark);
                --mark-bg: \(ValentinePalette.highlightFillCSSDark);
                --mark-text: \(ValentinePalette.highlightTextCSSDark);
                --h1: \(ValentinePalette.headingHex(for: 1, isDark: true));
                --h2: \(ValentinePalette.headingHex(for: 2, isDark: true));
                --h3: \(ValentinePalette.headingHex(for: 3, isDark: true));
                --h4: \(ValentinePalette.headingHex(for: 4, isDark: true));
                --h5: \(ValentinePalette.headingHex(for: 5, isDark: true));
                --h6: \(ValentinePalette.headingHex(for: 6, isDark: true));
            """ : ""

            let previewOverrideCSS = """
                <style>
                  :root, html {
                    color-scheme: \(colorSchemeCSS);
                    background-color: var(--bg, transparent);
                    \(explicitDarkVars)
                  }
                  body { padding-top: 72px; }
                </style>
                """

            return baseHTML.replacingOccurrences(of: "</head>", with: "\(previewOverrideCSS)\n</head>")
        }
    
    // MARK: - Wrapper AppKit WKWebView
    
    private struct ValentineWebViewRepresentable: NSViewRepresentable {
        let html: String
        let backgroundColor: NSColor
        let appearance: NSAppearance?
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
                        let resolvedAppearance = appearance ?? NSApp.effectiveAppearance
                        webView.autoresizingMask = [.width, .height]
                        webView.navigationDelegate = context.coordinator
                        webView.appearance = resolvedAppearance
                        resolvedAppearance.performAsCurrentDrawingAppearance {
                            webView.underPageBackgroundColor = backgroundColor
                        }
                        context.coordinator.loadInitial(html: html, into: webView)
                        return webView
                    }
                    
                    func updateNSView(_ nsView: WKWebView, context: Context) {
                        context.coordinator.onScrollProgressChanged = onScrollProgressChanged
                        let resolvedAppearance = appearance ?? NSApp.effectiveAppearance
                        if nsView.appearance?.name != resolvedAppearance.name {
                            nsView.appearance = resolvedAppearance
                        }
                        resolvedAppearance.performAsCurrentDrawingAppearance {
                            nsView.underPageBackgroundColor = backgroundColor
                        }
                        context.coordinator.update(html: html, into: nsView)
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
