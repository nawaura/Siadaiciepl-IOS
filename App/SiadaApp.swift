import SwiftUI
import WebKit

@main
struct SiadaApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

final class Scanner: NSObject, ObservableObject, WKScriptMessageHandler, WKUIDelegate {
    @Published var wagons: [String: [String]] = [:]
    @Published var log: [String] = []

    private(set) var webView: WKWebView!
    private let home = URL(string: "https://ebilet.intercity.pl/")!

    override init() {
        super.init()
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.preferredContentMode = .desktop

        if let url = Bundle.main.url(forResource: "hook", withExtension: "js"),
           let source = try? String(contentsOf: url, encoding: .utf8) {
            // Wszystkie ramki: schemat wagonu jest w ramce z grm-bb.intercity.pl
            config.userContentController.addUserScript(
                WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        } else {
            log.append("Brak hook.js w aplikacji")
        }
        config.userContentController.add(self, name: "siada")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: home))
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        switch type {
        case "wagon":
            let wagon = body["wagon"] as? String ?? "?"
            let seats = body["seats"] as? [String] ?? []
            wagons[wagon] = seats
            add("Wagon \(wagon): wolnych \(seats.count)")
        case "sklad":
            wagons = [:]
            add("Odczytano sklad pociagu")
        case "error":
            add("Blad \(body["status"] as? Int ?? 0): \(body["url"] as? String ?? "")")
        case "frame":
            add("Zaladowano: \(body["host"] as? String ?? "")")
        default:
            break
        }
    }

    // Linki otwierane w nowym oknie ladujemy w tym samym
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }

    private func add(_ line: String) {
        log.append(line)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    var report: String {
        let seats = wagons.keys.sorted().map { "Wagon \($0): \(wagons[$0]!.joined(separator: ", "))" }
        return (["iOS \(UIDevice.current.systemVersion)"] + seats + ["---"] + log).joined(separator: "\n")
    }

    func reload() {
        wagons = [:]
        log = []
        webView.load(URLRequest(url: home))
    }
}

struct WebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct ContentView: View {
    @StateObject private var scanner = Scanner()

    var body: some View {
        VStack(spacing: 0) {
            WebView(webView: scanner.webView)
            Divider()
            HStack {
                Text(scanner.wagons.isEmpty ? "Czekam na schemat wagonu" : "Odczyt dziala")
                    .font(.headline)
                Spacer()
                Button("Od nowa") { scanner.reload() }
                Button("Kopiuj raport") { UIPasteboard.general.string = scanner.report }
            }
            .padding(8)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(scanner.wagons.keys.sorted(), id: \.self) { w in
                        Text("Wagon \(w): \(scanner.wagons[w]!.joined(separator: ", "))")
                            .bold()
                    }
                    ForEach(Array(scanner.log.enumerated().reversed()), id: \.offset) { item in
                        Text(item.element).foregroundColor(.secondary)
                    }
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
            }
            .frame(height: 160)
        }
    }
}
