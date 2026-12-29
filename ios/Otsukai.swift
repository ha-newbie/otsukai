import SwiftUI
import WebKit
import UniformTypeIdentifiers

@main
struct OtsukaiApp: App {
    var body: some Scene {
        WindowGroup { Shell() }
    }
}

struct Shell: View {
    @StateObject private var bridge = ReaderBridge()
    var body: some View {
        Browser(web: bridge.app)
            .ignoresSafeArea(.container, edges: .bottom)
            .sheet(isPresented: $bridge.presented, onDismiss: bridge.cancel) {
                NavigationStack {
                    Browser(web: bridge.reader)
                        .navigationTitle("クックパッド")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("閉じる") { bridge.cancel() }
                            }
                        }
                        .safeAreaInset(edge: .bottom) {
                            VStack(spacing: 10) {
                                Text(bridge.note).font(.footnote)
                                Button("表示中の材料を取り込む") { bridge.capture() }
                                    .buttonStyle(.borderedProminent).tint(Color(red: 0.23, green: 0.44, blue: 0.32))
                                    .controlSize(.large).disabled(!bridge.ready)
                            }.padding().frame(maxWidth: .infinity).background(.regularMaterial)
                        }
                }
            }
    }
}

struct Browser: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

@MainActor
final class ReaderBridge: NSObject, ObservableObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKURLSchemeHandler {
    @Published var presented = false
    @Published var ready = false
    @Published var note = ""
    private var pending: ((Any?, String?) -> Void)?
    private(set) lazy var app: WKWebView = {
        let config = WKWebViewConfiguration()
        // A custom app scheme can lack secure-context randomUUID in WebKit.
        let uuid = """
        if (!crypto.randomUUID) crypto.randomUUID = () => {
          const bytes = crypto.getRandomValues(new Uint8Array(16));
          bytes[6] = (bytes[6] & 15) | 64;
          bytes[8] = (bytes[8] & 63) | 128;
          return [...bytes].map((v,i) => ([4,6,8,10].includes(i) ? '-' : '') + v.toString(16).padStart(2,'0')).join('');
        }
        """
        config.userContentController.addUserScript(WKUserScript(source: uuid, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.setURLSchemeHandler(self, forURLScheme: "otsukai")
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "ingredients")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.load(URLRequest(url: URL(string: "otsukai://local/index.html")!))
        return view
    }()
    private(set) lazy var reader: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        return view
    }()
    private func allowed(_ url: URL) -> Bool {
        url.scheme == "https" && ["cookpad.com", "www.cookpad.com"].contains(url.host ?? "")
            && url.port == nil && url.user == nil && url.password == nil
            && url.path.range(of: #"^/(jp/recipes|recipe)/[0-9]+([-/]|$)"#, options: .regularExpression) != nil
    }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, message.webView === app, pending == nil,
              let raw = message.body as? String, let url = URL(string: raw), allowed(url)
        else { replyHandler(nil, "IMP-4001"); return }
        pending = replyHandler
        ready = false
        note = "読み込み中…"
        presented = true
        #if DEBUG
        if CommandLine.arguments.contains("-sample"), let html = resource("sample.html") {
            reader.loadHTMLString(html, baseURL: url)
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.capture() }
            return
        }
        #endif
        reader.load(URLRequest(url: url))
    }
    func cancel() {
        reader.stopLoading()
        pending?(nil, nil)
        pending = nil
        presented = false
    }
    private func resource(_ file: String) -> String? {
        guard let root = Bundle.main.resourceURL else { return nil }
        return try? String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
    }
    func capture() {
        guard ready, let url = reader.url, allowed(url), let script = resource("capture.js") else {
            note = "IMP-4001　対象のレシピを開いてください"; return
        }
        ready = false
        reader.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
            guard let self, self.reader.url == url, self.pending != nil else { return }
            guard case .success(let value) = result, let json = value as? String,
                  json.utf8.count <= 100000 else {
                self.note = "IMP-4005　材料を読めませんでした"
                self.ready = true
                return
            }
            self.pending?(json, nil)
            self.pending = nil
            self.presented = false
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, action.targetFrame?.isMainFrame == true else {
            decisionHandler(.cancel); return
        }
        if webView === reader {
            decisionHandler(allowed(url) ? .allow : .cancel)
        } else if url.scheme == "otsukai", url.host == "local" {
            decisionHandler(.allow)
        } else {
            if action.navigationType == .linkActivated && url.scheme == "https" { UIApplication.shared.open(url) }
            decisionHandler(.cancel)
        }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === reader {
            ready = true
            note = "材料欄を確認して取り込んでください"
        }
        #if DEBUG
        if webView === app && CommandLine.arguments.contains("-sample") {
            app.evaluateJavaScript(resource("demo.js") ?? "")
        }
        #endif
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if webView === reader { note = "IMP-2003　ページを開けませんでした"; ready = false }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
    }
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, url.host == "local", let root = Bundle.main.resourceURL,
              !url.pathComponents.contains("..") else { task.didFailWithError(URLError(.badURL)); return }
        let file = root.appendingPathComponent("web").appendingPathComponent(url.path)
        guard let data = try? Data(contentsOf: file) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let mime = file.pathExtension == "js" ? "text/javascript" : UTType(filenameExtension: file.pathExtension)?.preferredMIMEType
        task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
