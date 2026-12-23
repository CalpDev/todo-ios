import AppIntents
import Foundation
import WidgetKit

/// Widget configuration: optional server URL and access token.
struct NextTaskConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Sıradaki Görev"
    static var description = IntentDescription("Sunucudan sıradaki görevi gösterir. Boş bırakılırsa örnek veri gösterilir.")

    @Parameter(title: "Sunucu adresi (https)")
    var serverURL: String?

    @Parameter(title: "Erişim anahtarı")
    var accessToken: String?

    init() {}
}

/// Interactive "Bitti" button. In the prototype it only increments a local tap counter.
struct MarkDoneIntent: AppIntent {
    static var title: LocalizedStringResource = "Bitti"
    static var description = IntentDescription("Görevi bitti olarak işaretler (prototip: sayaç artırır).")
    static var isDiscoverable: Bool = false

    @Parameter(title: "Görev")
    var taskID: Int

    init() {}

    init(taskID: Int) {
        self.taskID = taskID
    }

    func perform() async throws -> some IntentResult {
        TapStore.increment()
        return .result()
    }
}

/// Tap counter stored in the widget extension's own UserDefaults (no App Group).
enum TapStore {
    private static let key = "doneTapCount"

    static var count: Int {
        UserDefaults.standard.integer(forKey: key)
    }

    static func increment() {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: key) + 1, forKey: key)
    }
}
