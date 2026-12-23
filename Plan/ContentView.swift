import SwiftUI

struct ContentView: View {
    @StateObject private var store = CredentialsStore()
    @State private var showingSettings = false
    @State private var loadError: String?
    @State private var isLoading = false
    @State private var reloadToken = 0

    var body: some View {
        Group {
            if let credentials = store.credentials {
                mainWebContainer(credentials: credentials)
            } else {
                SetupView(store: store)
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(store: store)
        }
    }

    @ViewBuilder
    private func mainWebContainer(credentials: ServerCredentials) -> some View {
        ZStack {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()

            PlanWebView(
                credentials: credentials,
                reloadToken: reloadToken,
                loadError: $loadError,
                isLoading: $isLoading,
                onOpenSettings: { showingSettings = true }
            )
            .id(credentials)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let errorText = loadError {
                OfflineErrorView(
                    message: errorText,
                    onRetry: {
                        loadError = nil
                        reloadToken &+= 1
                    },
                    onOpenSettings: {
                        showingSettings = true
                    }
                )
            }
        }
        .onChange(of: credentials) { _, _ in
            loadError = nil
            reloadToken &+= 1
        }
    }
}

private struct OfflineErrorView: View {
    let message: String
    let onRetry: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)

            VStack(spacing: 16) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 48, weight: .medium))
                    .foregroundStyle(.secondary)

                Text("Bağlantı Kurulamadı")
                    .font(.title3.bold())

                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                HStack(spacing: 12) {
                    Button(action: onRetry) {
                        Label("Tekrar dene", systemImage: "arrow.clockwise")
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(action: onOpenSettings) {
                        Label("Ayarlar", systemImage: "gearshape")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.top, 4)
            }
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ContentView()
}
