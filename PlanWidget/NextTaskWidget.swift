import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Entry

enum TaskState {
    case sample(TaskItem)
    case loaded(TaskItem)
    case failed(String)

    var task: TaskItem? {
        switch self {
        case .sample(let t), .loaded(let t): return t
        case .failed: return nil
        }
    }

    var isSample: Bool {
        if case .sample = self { return true }
        return false
    }
}

struct NextTaskEntry: TimelineEntry {
    let date: Date
    let state: TaskState
    let tapCount: Int

    static func sample(tapCount: Int = 0) -> NextTaskEntry {
        NextTaskEntry(date: Date(), state: .sample(.sample), tapCount: tapCount)
    }
}

// MARK: - Provider

struct NextTaskProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NextTaskEntry {
        .sample()
    }

    func snapshot(for configuration: NextTaskConfigIntent, in context: Context) async -> NextTaskEntry {
        if context.isPreview { return .sample(tapCount: TapStore.count) }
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

        let state: TaskState
        if url.isEmpty || token.isEmpty {
            state = .sample(.sample)
        } else {
            do {
                state = .loaded(try await TaskService.fetchNext(serverURL: url, token: token))
            } catch let error as TaskLoadError {
                state = .failed(error.message)
            } catch {
                state = .failed("Bilinmeyen hata")
            }
        }
        return NextTaskEntry(date: Date(), state: state, tapCount: TapStore.count)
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
        .description("Sıradaki görevi gösterir ve \"Bitti\" ile işaretlemenizi sağlar.")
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
            RectangularView(entry: entry)
        case .systemMedium:
            MediumView(entry: entry)
        default:
            SmallView(entry: entry)
        }
    }
}

private struct HeaderLabel: View {
    let state: TaskState

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "list.bullet.clipboard")
            Text(state.isSample ? "Örnek" : "Sıradaki")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }
}

private struct DoneButton: View {
    let taskID: Int

    var body: some View {
        Button(intent: MarkDoneIntent(taskID: taskID)) {
            Label("Bitti", systemImage: "checkmark")
                .font(.caption.weight(.semibold))
        }
        .buttonStyle(.borderedProminent)
        .tint(.green)
    }
}

private struct TapCountLabel: View {
    let count: Int

    var body: some View {
        Text("Dokunma: \(count)")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .contentTransition(.numericText())
    }
}

private struct ErrorView: View {
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Hata", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .lineLimit(2)
        }
    }
}

private func detailText(_ task: TaskItem) -> String? {
    var parts: [String] = []
    if let due = task.due, !due.isEmpty { parts.append(due) }
    if let minutes = task.minutes { parts.append("\(minutes) dk") }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

private struct SmallView: View {
    let entry: NextTaskEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HeaderLabel(state: entry.state)
            if let task = entry.state.task {
                Text(task.title)
                    .font(.headline)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                TapCountLabel(count: entry.tapCount)
                DoneButton(taskID: task.id)
            } else if case .failed(let message) = entry.state {
                ErrorView(message: message)
                Spacer(minLength: 0)
                TapCountLabel(count: entry.tapCount)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MediumView: View {
    let entry: NextTaskEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HeaderLabel(state: entry.state)
                if let task = entry.state.task {
                    Text(task.title)
                        .font(.headline)
                        .lineLimit(2)
                    Text(task.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let detail = detailText(task) {
                        Label(detail, systemImage: "clock")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else if case .failed(let message) = entry.state {
                    ErrorView(message: message)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 6) {
                Spacer(minLength: 0)
                TapCountLabel(count: entry.tapCount)
                if let task = entry.state.task {
                    DoneButton(taskID: task.id)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct RectangularView: View {
    let entry: NextTaskEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let task = entry.state.task {
                Text(entry.state.isSample ? "Örnek görev" : "Sıradaki")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                Text(task.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(detailText(task) ?? task.reason)
                    .font(.caption2)
                    .lineLimit(1)
            } else if case .failed(let message) = entry.state {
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
    NextTaskEntry.sample(tapCount: 3)
    NextTaskEntry(date: .now, state: .failed("Bağlantı hatası"), tapCount: 3)
}

#Preview(as: .systemMedium) {
    NextTaskWidget()
} timeline: {
    NextTaskEntry.sample(tapCount: 1)
}

#Preview(as: .accessoryRectangular) {
    NextTaskWidget()
} timeline: {
    NextTaskEntry.sample()
}
