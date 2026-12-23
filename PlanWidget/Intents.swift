import AppIntents
import Foundation
import WidgetKit

// MARK: - Widget Configuration Intents

struct NextTaskConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Sıradaki Görev"
    static var description = IntentDescription("Sunucudan sıradaki görevi gösterir. Boş bırakılırsa örnek veri gösterilir.")

    @Parameter(title: "Sunucu adresi (https)")
    var serverURL: String?

    @Parameter(title: "Erişim anahtarı")
    var accessToken: String?

    init() {}
}

struct TodayConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Bugün"
    static var description = IntentDescription("Bugün kalan takvim öğelerini ve görevleri listeler. Boş bırakılırsa örnek veri gösterilir.")

    @Parameter(title: "Sunucu adresi (https)")
    var serverURL: String?

    @Parameter(title: "Erişim anahtarı")
    var accessToken: String?

    init() {}
}

struct CountdownConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Geri Sayım"
    static var description = IntentDescription("Yaklaşan etkinliğe kalan gün sayısını gösterir. Boş bırakılırsa örnek veri gösterilir.")

    @Parameter(title: "Sunucu adresi (https)")
    var serverURL: String?

    @Parameter(title: "Erişim anahtarı")
    var accessToken: String?

    @Parameter(title: "Kelime")
    var keyword: String?

    init() {}
}

// MARK: - Interactive "Bitti" Button Intent

struct MarkDoneIntent: AppIntent {
    static var title: LocalizedStringResource = "Bitti"
    static var description = IntentDescription("Görevi tamamlandı olarak işaretler.")
    static var isDiscoverable: Bool = false

    @Parameter(title: "Görev")
    var taskID: Int

    @Parameter(title: "Sunucu adresi")
    var serverURL: String

    @Parameter(title: "Erişim anahtarı")
    var accessToken: String

    init() {}

    init(taskID: Int, serverURL: String, accessToken: String) {
        self.taskID = taskID
        self.serverURL = serverURL
        self.accessToken = accessToken
    }

    func perform() async throws -> some IntentResult {
        let cleanURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)

        // In sample mode, do nothing.
        guard !cleanURL.isEmpty, !cleanToken.isEmpty else {
            return .result()
        }

        do {
            try await PlanAPI.markTaskDone(
                serverURL: cleanURL,
                token: cleanToken,
                taskID: taskID
            )
            DoneErrorStore.clear()
        } catch let error as PlanAPIError {
            DoneErrorStore.save(message: error.shortMessage, taskID: taskID)
        } catch {
            DoneErrorStore.save(message: "İşlem başarısız", taskID: taskID)
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Extension UserDefaults Store for Last Action Error

enum DoneErrorStore {
    private static let messageKey = "lastMarkDoneErrorMessage"
    private static let taskIDKey = "lastMarkDoneErrorTaskID"
    private static let legacyTapKey = "doneTapCount"

    static var lastError: String? {
        let value = UserDefaults.standard.string(forKey: messageKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }

    static var failedTaskID: Int? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: taskIDKey) != nil else { return nil }
        return defaults.integer(forKey: taskIDKey)
    }

    static func save(message: String, taskID: Int) {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: legacyTapKey)
        defaults.set(message, forKey: messageKey)
        defaults.set(taskID, forKey: taskIDKey)
    }

    static func clear() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: legacyTapKey)
        defaults.removeObject(forKey: messageKey)
        defaults.removeObject(forKey: taskIDKey)
    }
}
