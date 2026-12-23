import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

// MARK: - Expiring Local-Only Pasteboard Helper

private enum WidgetClipboard {
    static func copy(_ text: String) {
        let items: [[String: Any]] = [
            [UTType.utf8PlainText.identifier: text]
        ]
        UIPasteboard.general.setItems(
            items,
            options: [
                .expirationDate: Date().addingTimeInterval(2 * 60),
                .localOnly: true
            ]
        )
    }
}

// MARK: - First-Start Setup Screen

struct SetupView: View {
    @ObservedObject var store: CredentialsStore

    @State private var serverURL: String = ""
    @State private var accessToken: String = ""
    @State private var revealToken: Bool = false
    @State private var isChecking: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Plan Sunucusuna Bağlan", systemImage: "calendar.badge.checkmark")
                            .font(.headline)
                        Text("Devam etmek için HTTPS sunucu adresinizi ve erişim anahtarınızı girin. Bilgiler doğrulandıktan sonra cihazınızın Anahtarlık (Keychain) deposunda güvenle saklanır.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Bağlantı Bilgileri") {
                    TextField("https://plan.ornek.com", text: $serverURL)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isChecking)

                    HStack {
                        Group {
                            if revealToken {
                                TextField("Erişim anahtarı", text: $accessToken)
                            } else {
                                SecureField("Erişim anahtarı", text: $accessToken)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isChecking)

                        Button {
                            revealToken.toggle()
                        } label: {
                            Image(systemName: revealToken ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(revealToken ? "Anahtarı gizle" : "Anahtarı göster")
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Spacer()
                            if isChecking {
                                ProgressView()
                                    .padding(.trailing, 6)
                                Text("Doğrulanıyor…")
                            } else {
                                Text("Doğrula ve Kaydet")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isChecking)
                }
            }
            .navigationTitle("Kurulum")
        }
    }

    private func submit() async {
        errorMessage = nil
        isChecking = true
        defer { isChecking = false }

        do {
            try await store.verifyAndSave(serverURL: serverURL, accessToken: accessToken)
        } catch let error as PlanAPIError {
            errorMessage = error.detailedMessage
        } catch let error as KeychainError {
            errorMessage = error.message
        } catch {
            errorMessage = "Beklenmeyen bir hata oluştu."
        }
    }
}

// MARK: - Settings Screen

struct SettingsView: View {
    @ObservedObject var store: CredentialsStore
    @Environment(\.dismiss) private var dismiss

    @State private var serverURL: String = ""
    @State private var accessToken: String = ""
    @State private var revealToken: Bool = false
    @State private var isSaving: Bool = false
    @State private var errorMessage: String?
    @State private var statusMessage: String?
    @State private var confirmDelete: Bool = false

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sunucu ve Erişim Anahtarı") {
                    TextField("https://plan.ornek.com", text: $serverURL)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isSaving)

                    HStack {
                        Group {
                            if revealToken {
                                TextField("Erişim anahtarı", text: $accessToken)
                            } else {
                                SecureField("Erişim anahtarı", text: $accessToken)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(isSaving)

                        Button {
                            revealToken.toggle()
                        } label: {
                            Image(systemName: revealToken ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(revealToken ? "Anahtarı gizle" : "Anahtarı göster")
                    }

                    Button {
                        Task { await saveChanges() }
                    } label: {
                        HStack {
                            if isSaving {
                                ProgressView()
                                    .padding(.trailing, 6)
                                Text("Doğrulanıyor…")
                            } else {
                                Label("Doğrula ve Güncelle", systemImage: "checkmark.circle")
                            }
                        }
                    }
                    .disabled(isSaving)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                if let statusMessage {
                    Section {
                        Label(statusMessage, systemImage: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                }

                if let saved = store.credentials {
                    Section {
                        Button {
                            WidgetClipboard.copy("\(saved.serverURL)\n\(saved.accessToken)")
                            statusMessage = "Adres ve anahtar panoya kopyalandı (2 dk geçerli, yalnızca bu cihaz)."
                        } label: {
                            Label("Adresi ve Anahtarı Kopyala", systemImage: "doc.on.doc")
                        }

                        Button {
                            WidgetClipboard.copy(saved.serverURL)
                            statusMessage = "Sunucu adresi panoya kopyalandı (2 dk geçerli)."
                        } label: {
                            Label("Sunucu Adresini Kopyala", systemImage: "link")
                        }

                        Button {
                            WidgetClipboard.copy(saved.accessToken)
                            statusMessage = "Erişim anahtarı panoya kopyalandı (2 dk geçerli)."
                        } label: {
                            Label("Erişim Anahtarını Kopyala", systemImage: "key")
                        }

                        Button {
                            WidgetCenter.shared.reloadAllTimelines()
                            statusMessage = "Widget zaman çizelgeleri yenilendi."
                        } label: {
                            Label("Widget'ları Yenile", systemImage: "arrow.clockwise")
                        }
                    } header: {
                        Text("Widget Ayarları")
                    } footer: {
                        Text("Kopyalanan bilgiler başka cihazlara aktarılmaz ve 2 dakika sonra panodan otomatik silinir.")
                    }

                    Section {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Sunucu Bilgilerini Sil", systemImage: "trash")
                        }
                        .disabled(isSaving)
                    }
                }

                Section("Hakkında") {
                    LabeledContent("Sürüm", value: versionText)
                }
            }
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let current = store.credentials {
                    serverURL = current.serverURL
                    accessToken = current.accessToken
                }
            }
            .alert("Bilgiler Silinsin mi?", isPresented: $confirmDelete) {
                Button("İptal", role: .cancel) {}
                Button("Sil", role: .destructive) {
                    Task { await deleteCredentials() }
                }
            } message: {
                Text("Kayıtlı sunucu adresi, erişim anahtarı ve yerel oturum verileri bu cihazdan silinecek.")
            }
        }
    }

    private func saveChanges() async {
        errorMessage = nil
        statusMessage = nil
        isSaving = true
        defer { isSaving = false }

        do {
            try await store.verifyAndSave(serverURL: serverURL, accessToken: accessToken)
            if let current = store.credentials {
                serverURL = current.serverURL
            }
            statusMessage = "Bilgiler doğrulandı ve kaydedildi."
        } catch let error as PlanAPIError {
            errorMessage = error.detailedMessage
        } catch let error as KeychainError {
            errorMessage = error.message
        } catch {
            errorMessage = "Beklenmeyen bir hata oluştu."
        }
    }

    private func deleteCredentials() async {
        errorMessage = nil
        statusMessage = nil
        do {
            try await store.clearCredentials()
            dismiss()
        } catch let error as KeychainError {
            errorMessage = error.message
        } catch {
            errorMessage = "Bilgiler silinemedi."
        }
    }
}
