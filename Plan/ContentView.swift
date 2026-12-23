import SwiftUI
import WidgetKit

struct ContentView: View {
    @State private var reloadCount = 0

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Sürüm \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            Text("Plan çalışıyor")
                .font(.largeTitle.bold())

            Text(versionText)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                WidgetCenter.shared.reloadAllTimelines()
                reloadCount += 1
            } label: {
                Label("Widget'ları yenile", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)

            if reloadCount > 0 {
                Text("Yenileme istendi (\(reloadCount))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text("Widget'ı ana ekrana veya kilit ekranına ekleyin. Sunucu adresi ve erişim anahtarı widget ayarlarından girilir.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
