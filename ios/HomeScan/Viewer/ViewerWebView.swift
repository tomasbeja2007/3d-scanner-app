import SwiftUI
import WebKit
import HomeScanCore
import os

enum ViewerMode: String, Sendable { case dollhouse, plan, pano }

/// Swift side of the viewer bridge (web/src/bridge.ts): `window.HomeScanViewer` for calls in,
/// `webkit.messageHandlers.homescan` for events out.
@Observable
final class ViewerController {
    private(set) var isReady = false
    private(set) var hasWebGL = true
    private(set) var mode: ViewerMode = .dollhouse
    private(set) var failure: String?
    @ObservationIgnored weak var webView: WKWebView?
    @ObservationIgnored var onSpotTapped: ((String) -> Void)?
    @ObservationIgnored var onRoomTapped: ((String) -> Void)?

    func setMode(_ m: ViewerMode) { call("window.HomeScanViewer?.setMode(\(js(m.rawValue)))") }
    func focusRoom(_ id: String) { call("window.HomeScanViewer?.focusRoom(\(js(id)))") }
    func singleRoom(_ id: String?) { call("window.HomeScanViewer?.singleRoom(\(id.map(js) ?? "null"))") }
    func diveTo(_ spotId: String) { call("window.HomeScanViewer?.diveTo(\(js(spotId)))") }
    func setLanguage(_ lang: ExportLanguage) { call("window.HomeScanViewer?.setLanguage(\(js(lang.rawValue)))") }

    /// Dollhouse cover for the project card (JPEG from the viewer's canvas).
    func captureCover() async -> Data? {
        guard isReady, hasWebGL, let webView else { return nil }
        let value = try? await webView.callAsyncJavaScript("return await window.HomeScanViewer.captureCover()", contentWorld: .page)
        guard let url = value as? String, let comma = url.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(url[url.index(after: comma)...]))
    }

    func receive(_ body: Any) {
        guard let msg = body as? [String: Any], let type = msg["type"] as? String else { return }
        switch type {
        case "ready":
            isReady = true
            hasWebGL = msg["webgl"] as? Bool ?? true
        case "modeChanged":
            if let m = (msg["mode"] as? String).flatMap(ViewerMode.init(rawValue:)) { mode = m }
        case "spotTapped": if let id = msg["spotId"] as? String { onSpotTapped?(id) }
        case "roomTapped": if let id = msg["roomId"] as? String { onRoomTapped?(id) }
        case "error":
            failure = msg["message"] as? String
            AppLog.viewer.error("viewer error: \(self.failure ?? "", privacy: .public)")
        default: break
        }
    }

    func didStartLoading() { isReady = false; failure = nil }

    private func call(_ script: String) {
        guard isReady else { return }
        webView?.evaluateJavaScript(script, completionHandler: nil)
    }

    private func js(_ s: String) -> String {
        String(data: (try? JSONEncoder().encode(s)) ?? Data("\"\"".utf8), encoding: .utf8) ?? "\"\""
    }
}

/// The bundled offline viewer in a WKWebView: opaque dark background, no bounce, file access limited
/// to the project folder (panoramas load by relative path).
struct ViewerWebView: UIViewRepresentable {
    let htmlURL: URL
    let readAccess: URL
    let controller: ViewerController
    /// Bump to reload (geometry changed).
    var revision = 0

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(WeakScriptHandler(target: context.coordinator), name: "homescan")
        config.allowsInlineMediaPlayback = true
        config.suppressesIncrementalRendering = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = HSUIColor.bgBase
        web.scrollView.backgroundColor = HSUIColor.bgBase
        web.scrollView.bounces = false
        web.scrollView.isScrollEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = context.coordinator
        #if DEBUG
        web.isInspectable = true
        #endif
        controller.webView = web
        load(web, context: context)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        if context.coordinator.loadedRevision != revision || context.coordinator.loadedURL != htmlURL { load(web, context: context) }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "homescan")
    }

    private func load(_ web: WKWebView, context: Context) {
        context.coordinator.loadedRevision = revision
        context.coordinator.loadedURL = htmlURL
        controller.didStartLoading()
        web.loadFileURL(htmlURL, allowingReadAccessTo: readAccess)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let controller: ViewerController
        var loadedRevision = -1
        var loadedURL: URL?
        init(controller: ViewerController) { self.controller = controller }

        func receive(_ message: WKScriptMessage) { controller.receive(message.body) }

        /// Links in the tour (tel:, wa.me) leave the app; everything else stays local.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if url.isFileURL || url.scheme == "about" || url.scheme == "data" || url.scheme == "blob" { return .allow }
            if ["tel", "https", "mailto"].contains(url.scheme ?? "") { await UIApplication.shared.open(url) }
            return .cancel
        }
    }
}

/// Avoids the WKUserContentController → handler retain cycle.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: ViewerWebView.Coordinator?
    init(target: ViewerWebView.Coordinator) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.receive(message)
    }
}

/// Writes the in-app viewer page into the project folder (panoramas referenced as files there).
enum ViewerDocument {
    static let fileName = "viewer.html"

    static func prepare(geometry: ProjectGeometry, files: ProjectFiles, lang: ExportLanguage, contact: TourData.Contact?) async -> URL? {
        let url = files.root.appending(path: fileName)
        do {
            let template = try TourHTMLBuilder.template()
            try await Self.write(template: template, geometry: geometry, lang: lang, contact: contact, to: url)
            return url
        } catch {
            AppLog.viewer.error("viewer page failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    @concurrent nonisolated private static func write(template: String, geometry: ProjectGeometry, lang: ExportLanguage,
                                                      contact: TourData.Contact?, to url: URL) async throws {
        let html = try TourHTMLBuilder.buildInApp(template: template, geometry: geometry, lang: lang, contact: contact)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try html.write(to: url, atomically: true, encoding: .utf8)
    }
}
