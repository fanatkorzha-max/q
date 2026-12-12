import SwiftUI
import WebKit
import UIKit

private let bgColor = UIColor(red: 3 / 255, green: 6 / 255, blue: 15 / 255, alpha: 1)

/// Главный экран: страница пульта на весь экран. Настройки: долгое нажатие (секунда) на верхнюю полосу.
struct ContentView: View {
    @AppStorage("addr") private var addr: String = ""
    @AppStorage("platform") private var platform: Int = 1
    @State private var showSettings = false
    @State private var failed = false

    private var pultURL: URL? {
        guard !addr.isEmpty else { return nil }
        return URL(string: "http://\(addr)/pult?p=\(platform)")
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(bgColor).ignoresSafeArea()

            if let url = pultURL {
                PultWebView(url: url, failed: $failed)
                    .ignoresSafeArea(edges: .bottom)
            }

            if failed {
                VStack(spacing: 12) {
                    Text("Нет связи с сервером")
                        .font(.title2).bold()
                    Text("Проверьте, что телефон подключён к Wi-Fi табло и сервер запущен. Повторная попытка каждые 3 секунды.")
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.gray)
                    Button("Настройки") { showSettings = true }
                        .buttonStyle(.borderedProminent)
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(bgColor))
            }

            // невидимая полоса сверху: долгое нажатие открывает настройки
            Color.clear
                .frame(height: 56)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 1.0) { showSettings = true }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(addr: $addr, platform: $platform)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true      // экран не гаснет
            if addr.isEmpty { showSettings = true }
        }
    }
}

/// Окно с веб-страницей пульта.
struct PultWebView: UIViewRepresentable {
    let url: URL
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.userContentController.add(context.coordinator, name: "pult")

        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = bgColor
        web.scrollView.backgroundColor = bgColor
        web.scrollView.bounces = false
        web.navigationDelegate = context.coordinator
        context.coordinator.web = web
        context.coordinator.load(url)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.currentURL != url { context.coordinator.load(url) }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: PultWebView
        weak var web: WKWebView?
        var currentURL: URL?
        private let haptic = UIImpactFeedbackGenerator(style: .medium)

        init(_ parent: PultWebView) { self.parent = parent }

        func load(_ url: URL) {
            currentURL = url
            web?.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8))
        }

        // страница пульта просит «отклик» при нажатии кнопки
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            haptic.impactOccurred()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async { self.parent.failed = false }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            fail()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            fail()
        }

        private func fail() {
            DispatchQueue.main.async { self.parent.failed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self = self, let url = self.currentURL else { return }
                self.load(url)
            }
        }
    }
}

/// Окно настроек: адрес сервера и номер помоста.
struct SettingsView: View {
    @Binding var addr: String
    @Binding var platform: Int
    @Environment(\.dismiss) private var dismiss
    @State private var a = ""
    @State private var p = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Сервер табло"),
                        footer: Text("Адрес виден в чёрном окне сервера, например 192.168.1.10:3000")) {
                    TextField("192.168.1.10:3000", text: $a)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                }
                Section(header: Text("Помост")) {
                    TextField("Номер помоста", text: $p)
                        .keyboardType(.numberPad)
                }
            }
            .navigationTitle("Настройки пульта")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }
                }
                if !addr.isEmpty {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") { dismiss() }
                    }
                }
            }
        }
        .onAppear {
            a = addr
            p = String(platform)
        }
        .interactiveDismissDisabled(addr.isEmpty)
    }

    private func save() {
        var s = a.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        s = s.replacingOccurrences(of: "http://", with: "").replacingOccurrences(of: "https://", with: "")
        while s.hasSuffix("/") { s.removeLast() }
        guard !s.isEmpty, let n = Int(p.trimmingCharacters(in: .whitespaces)), n >= 1 else { return }
        if !s.contains(":") { s += ":3000" }
        addr = s
        platform = n
        dismiss()
    }
}
