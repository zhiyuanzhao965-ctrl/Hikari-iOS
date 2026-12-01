import Foundation
import WebKit

// MARK: - WebKit XPath Evaluator & Hidden WKWebView Stream Sniffer (Kazumi-Compatible)

@MainActor
final class WebKitSnifferService: NSObject {
    static let shared = WebKitSnifferService()

    private lazy var xpathWebView: WKWebView = {
        let config = WKWebViewConfiguration()
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.loadHTMLString("<html><body></body></html>", baseURL: nil)
        return wv
    }()

    private var activeSnifferWebView: WKWebView?
    private var sniffContinuation: CheckedContinuation<URL?, Never>?
    private var sniffTimeoutTask: Task<Void, Never>?

    private override init() {
        super.init()
    }

    // MARK: - XPath Evaluation via Native WebKit DOMParser

    func evaluateSearchXPath(
        html: String,
        listXPath: String,
        nameXPath: String,
        resultXPath: String
    ) async -> [(name: String, href: String)] {
        let js = """
        const parser = new DOMParser();
        const doc = parser.parseFromString(htmlStr, 'text/html');
        function evalNodes(xpath, ctx) {
            const out = [];
            try {
                const snap = doc.evaluate(xpath, ctx, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
                for (let i = 0; i < snap.snapshotLength; i++) out.push(snap.snapshotItem(i));
            } catch (e) {}
            return out;
        }
        function evalString(xpath, ctx) {
            try {
                const res = doc.evaluate(xpath, ctx, null, XPathResult.FIRST_ORDERED_NODE_TYPE, null);
                const node = res.singleNodeValue;
                if (!node) return '';
                if (node.nodeType === Node.ATTRIBUTE_NODE) return (node.value || '').trim();
                return (node.textContent || '').trim();
            } catch (e) {
                try {
                    return (doc.evaluate(xpath, ctx, null, XPathResult.STRING_TYPE, null).stringValue || '').trim();
                } catch (e2) { return ''; }
            }
        }
        const rows = evalNodes(listXP, doc);
        const results = [];
        for (const row of rows) {
            let name = evalString(nameXP, row);
            let href = evalString(resultXP, row);
            if (!href) {
                const a = row.tagName === 'A' ? row : row.querySelector('a');
                if (a) href = a.getAttribute('href') || '';
            }
            if (!name) name = (row.textContent || '').trim();
            if (name && href) results.push({ name, href });
        }
        return results;
        """

        do {
            let raw = try await xpathWebView.callAsyncJavaScript(
                js,
                arguments: [
                    "htmlStr": html,
                    "listXP": listXPath,
                    "nameXP": nameXPath,
                    "resultXP": resultXPath
                ],
                in: nil,
                contentWorld: .page
            )
            guard let array = raw as? [[String: Any]] else { return [] }
            return array.compactMap { dict in
                guard let name = dict["name"] as? String,
                      let href = dict["href"] as? String else { return nil }
                return (name: name, href: href)
            }
        } catch {
            return []
        }
    }

    func evaluateRoadsXPath(
        html: String,
        roadsXPath: String,
        chapterXPath: String
    ) async -> [[(title: String, href: String)]] {
        let js = """
        const parser = new DOMParser();
        const doc = parser.parseFromString(htmlStr, 'text/html');
        function evalNodes(xpath, ctx) {
            const out = [];
            try {
                const snap = doc.evaluate(xpath, ctx, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
                for (let i = 0; i < snap.snapshotLength; i++) out.push(snap.snapshotItem(i));
            } catch (e) {}
            return out;
        }
        const roadNodes = evalNodes(roadsXP, doc);
        const roads = [];
        for (const rNode of roadNodes) {
            let chapters = evalNodes(chapterXP, rNode);
            if (chapters.length === 0) chapters = Array.from(rNode.querySelectorAll('a'));
            const eps = [];
            for (const ch of chapters) {
                const title = (ch.textContent || '').trim();
                const href = (ch.getAttribute && ch.getAttribute('href')) || (ch.querySelector && ch.querySelector('a') ? ch.querySelector('a').getAttribute('href') : '') || '';
                if (href) eps.push({ title: title || 'EP', href });
            }
            if (eps.length > 0) roads.push(eps);
        }
        return roads;
        """

        do {
            let raw = try await xpathWebView.callAsyncJavaScript(
                js,
                arguments: [
                    "htmlStr": html,
                    "roadsXP": roadsXPath,
                    "chapterXP": chapterXPath
                ],
                in: nil,
                contentWorld: .page
            )
            guard let outer = raw as? [[[String: Any]]] else { return [] }
            return outer.map { road in
                road.compactMap { dict in
                    guard let title = dict["title"] as? String,
                          let href = dict["href"] as? String else { return nil }
                    return (title: title, href: href)
                }
            }
        } catch {
            return []
        }
    }

    // MARK: - Hidden WKWebView Video Stream Sniffer (.m3u8 / .mp4)

    func sniffVideoURL(pageURL: URL, userAgent: String? = nil, timeoutSeconds: Double = 14) async -> URL? {
        cleanupSniffer()

        return await withCheckedContinuation { continuation in
            self.sniffContinuation = continuation

            let config = WKWebViewConfiguration()
            config.allowsInlineMediaPlayback = true
            config.mediaTypesRequiringUserActionForPlayback = []

            let controller = WKUserContentController()
            controller.add(self, name: "hikariSniffer")

            let hookScript = WKUserScript(
                source: Self.snifferJavaScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            controller.addUserScript(hookScript)
            config.userContentController = controller

            let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: config)
            if let ua = userAgent, !ua.isEmpty {
                wv.customUserAgent = ua
            }
            wv.navigationDelegate = self
            self.activeSnifferWebView = wv

            var request = URLRequest(url: pageURL)
            if let ua = userAgent, !ua.isEmpty {
                request.setValue(ua, forHTTPHeaderField: "User-Agent")
            }
            wv.load(request)

            sniffTimeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeoutSeconds))
                await MainActor.run {
                    self?.finishSniffing(with: nil)
                }
            }
        }
    }

    private func finishSniffing(with url: URL?) {
        guard let cont = sniffContinuation else { return }
        sniffContinuation = nil
        cleanupSniffer()
        cont.resume(returning: url)
    }

    private func cleanupSniffer() {
        sniffTimeoutTask?.cancel()
        sniffTimeoutTask = nil
        if let wv = activeSnifferWebView {
            wv.stopLoading()
            wv.configuration.userContentController.removeScriptMessageHandler(forName: "hikariSniffer")
            wv.navigationDelegate = nil
        }
        activeSnifferWebView = nil
    }

    private static func looksLikeMediaURL(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return false }
        if lower.contains(".m3u8") || lower.contains(".mp4") || lower.contains("mime=video") {
            if lower.contains("favicon") || lower.contains(".js") || lower.contains(".css") {
                return false
            }
            return true
        }
        return false
    }

    private static let snifferJavaScript: String = """
    (function() {
        function report(u) {
            if (!u || typeof u !== 'string') return;
            try {
                const abs = new URL(u, window.location.href).href;
                const low = abs.toLowerCase();
                if (low.includes('.m3u8') || low.includes('.mp4')) {
                    window.webkit.messageHandlers.hikariSniffer.postMessage(abs);
                }
            } catch (e) {}
        }

        const origFetch = window.fetch;
        if (origFetch) {
            window.fetch = function(input, init) {
                try {
                    const url = typeof input === 'string' ? input : (input && input.url);
                    report(url);
                } catch (e) {}
                return origFetch.apply(this, arguments);
            };
        }

        const origOpen = XMLHttpRequest.prototype.open;
        if (origOpen) {
            XMLHttpRequest.prototype.open = function(method, url) {
                try { report(url); } catch (e) {}
                return origOpen.apply(this, arguments);
            };
        }

        function scanDOM() {
            document.querySelectorAll('video, source').forEach(el => {
                if (el.src) report(el.src);
                if (el.currentSrc) report(el.currentSrc);
            });
        }

        setInterval(scanDOM, 650);
    })();
    """
}

extension WebKitSnifferService: WKScriptMessageHandler {
    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let raw = message.body as? String,
              Self.looksLikeMediaURL(raw),
              let url = URL(string: raw) else { return }
        Task { @MainActor in
            self.finishSniffing(with: url)
        }
    }
}

extension WebKitSnifferService: WKNavigationDelegate {
    nonisolated func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url, Self.looksLikeMediaURL(url.absoluteString) {
            Task { @MainActor in
                self.finishSniffing(with: url)
            }
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
