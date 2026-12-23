import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Entry & State

enum NextTaskState {
    case sample(ActiveTask)
    case task(ActiveTask)
    case empty(String)
    case failed(String)

    var activeTask: ActiveTask? {
        switch self {
        case .sample(let t), .task(let t): return t
        case .empty, .failed: return nil
        }
    }

    var isSample: Bool {
        if case .sample = self { return true }
        return false
    }
}

struct NextTaskEntry: TimelineEntry {
    let date: Date
    let state: NextTaskState
    let serverURL: String
    let accessToken: String
    let actionError: String?

    static func sample() -> NextTaskEntry {
        NextTaskEntry(
            date: Date(),
            state: .sample(.sample),
            serverURL: "",
            accessToken: "",
            actionError: nil
        )
    }
}

// MARK: - Provider

struct NextTaskProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NextTaskEntry {
        .sample()
    }

    func snapshot(for configuration: NextTaskConfigIntent, in context: Context) async -> NextTaskEntry {
        if context.isPreview { return .sample() }
        return await makeEntry(for: configuration)
    }

    func timeline(for configuration: NextTaskConfigIntent, in context: Context) async -> Timeline<NextTaskEntry> {
        let entry = await makeEntry(for: configuration)
        let next = Date().addingTimeInterval(30 * 60)
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func makeEntry(for configuration: NextTaskConfigIntent) async -> NextTaskEntry {
        let url = configuration.serverURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let token = configuration.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !url.isEmpty, !token.isEmpty else {
            return .sample()
        }

        do {
            let payload = try await PlanAPI.fetchNextTask(serverURL: url, token: token)
            if let active = payload.activeTask {
                if let failedID = DoneErrorStore.failedTaskID, failedID != active.id {
                    DoneErrorStore.clear()
                }
                return NextTaskEntry(
                    date: Date(),
                    state: .task(active),
                    serverURL: url,
                    accessToken: token,
                    actionError: DoneErrorStore.lastError
                )
            } else {
                DoneErrorStore.clear()
                return NextTaskEntry(
                    date: Date(),
                    state: .empty(payload.emptyReason),
                    serverURL: url,
                    accessToken: token,
                    actionError: nil
                )
            }
        } catch let error as PlanAPIError {
            return NextTaskEntry(
                date: Date(),
                state: .failed(error.shortMessage),
                serverURL: url,
                accessToken: token,
                actionError: DoneErrorStore.lastError
            )
        } catch {
            return NextTaskEntry(
                date: Date(),
                state: .failed("Bilinmeyen hata"),
                serverURL: url,
                accessToken: token,
                actionError: DoneErrorStore.lastError
            )
        }
    }
}

// MARK: - Widget

struct NextTaskWidget: Widget {
    let kind = "NextTaskWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: NextTaskConfigIntent.self, provider: NextTaskProvider()) { entry in
            NextTaskWidgetView(entry: entry)
        }
        .configurationDisplayName("Sıradaki Görev")
        .description("Sıradaki görevi gösterir ve \"Bitti\" ile tamamlamanızı sağlar.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

// MARK: - Views

struct NextTaskWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextTaskEntry

    var body: some View {
        content
            .containerBackground(for: .widget) {
                switch family {
                case .accessoryRectangular:
                    AccessoryWidgetBackground()
                default:
                    LinearGradient(
                        colors: [Color.blue.opacity(0.18), Color.blue.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryRectangular:
            NextTaskRectangularView(entry: entry)
        case .systemMedium:
            NextTaskMediumView(entry: entry)
        default:
            NextTaskSmallView(entry: entry)
        }
    }
}

private struct NextTaskHeaderLabel: View {
    let isSample: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "list.bullet.clipboard")
            Text(isSample ? "Örnek" : "Sıradaki")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }
}

private struct DoneButton: View {
    let taskID: Int
    let serverURL: String
    let accessToken: String

    var body: some View {
        Button(intent: MarkDoneIntent(taskID: taskID, serverURL: serverURL, accessToken: accessToken)) {
            Label("Bitti", systemImage: "checkmark")
                .font(.caption.weight(.semibold))
        }
        .buttonStyle(.borderedProminent)
        .tint(.green)
    }
}

private struct ActionErrorBanner: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.caption2.weight(.medium))
            .foregroundStyle(.orange)
            .lineLimit(1)
    }
}

private struct NextTaskErrorView: View {
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("Hata", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .lineLimit(3)
        }
    }
}

private struct NextTaskEmptyView: View {
    let reason: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.green)
            Text(reason)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
    }
}

private func detailText(_ task: ActiveTask) -> String? {
    var parts: [String] = []
    if let due = task.due, !due.isEmpty { parts.append(due) }
    if let minutes = task.minutes { parts.append("\(minutes) dk") }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

private struct NextTaskSmallView: View {
    let entry: NextTaskEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            NextTaskHeaderLabel(isSample: entry.state.isSample)
            switch entry.state {
            case .sample(let task), .task(let task):
                Text(task.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(entry.actionError == nil ? 3 : 2)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if let actionError = entry.actionError {
                    ActionErrorBanner(message: actionError)
                }
                DoneButton(
                    taskID: task.id,
                    serverURL: entry.serverURL,
                    accessToken: entry.accessToken
                )
            case .empty(let reason):
                Spacer(minLength: 0)
                NextTaskEmptyView(reason: reason)
                Spacer(minLength: 0)
            case .failed(let message):
                NextTaskErrorView(message: message)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct NextTaskMediumView: View {
    let entry: NextTaskEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                NextTaskHeaderLabel(isSample: entry.state.isSample)
                switch entry.state {
                case .sample(let task), .task(let task):
                    Text(task.title)
                        .font(.headline)
                        .lineLimit(2)
                    if !task.reason.isEmpty {
                        Text(task.reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(entry.actionError == nil ? 2 : 1)
                    }
                    if let actionError = entry.actionError {
                        ActionErrorBanner(message: actionError)
                    } else if let detail = detailText(task) {
                        Label(detail, systemImage: "clock")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                case .empty(let reason):
                    Spacer(minLength: 0)
                    NextTaskEmptyView(reason: reason)
                case .failed(let message):
                    NextTaskErrorView(message: message)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let task = entry.state.activeTask {
                VStack(alignment: .trailing, spacing: 6) {
                    Spacer(minLength: 0)
                    DoneButton(
                        taskID: task.id,
                        serverURL: entry.serverURL,
                        accessToken: entry.accessToken
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct NextTaskRectangularView: View {
    let entry: NextTaskEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            switch entry.state {
            case .sample(let task), .task(let task):
                Text(entry.state.isSample ? "Örnek görev" : "Sıradaki")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                Text(task.title)
                    .font(.headline)
                    .lineLimit(1)
                if let actionError = entry.actionError {
                    Text(actionError)
                        .font(.caption2)
                        .lineLimit(1)
                } else {
                    let sub = detailText(task) ?? task.reason
                    if !sub.isEmpty {
                        Text(sub)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            case .empty(let reason):
                Text("Sıradaki")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                Text(reason)
                    .font(.caption)
                    .lineLimit(2)
            case .failed(let message):
                Label("Hata", systemImage: "exclamationmark.triangle")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                Text(message)
                    .font(.caption)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Previews

#Preview(as: .systemSmall) {
    NextTaskWidget()
} timeline: {
    NextTaskEntry.sample()
    NextTaskEntry(
        date: .now,
        state: .empty("Bugün için bekleyen görev kalmadı"),
        serverURL: "",
        accessToken: "",
        actionError: nil
    )
    NextTaskEntry(
        date: .now,
        state: .failed("Bağlantı hatası"),
        serverURL: "",
        accessToken: "",
        actionError: nil
    )
}

#Preview(as: .systemMedium) {
    NextTaskWidget()
} timeline: {
    NextTaskEntry.sample()
}

#Preview(as: .accessoryRectangular) {
    NextTaskWidget()
} timeline: {
    NextTaskEntry.sample()
}
