import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Models & Entry

struct CountdownTarget: Hashable {
    let title: String
    let daysLeft: Int
    let dateLabel: String

    static let sample = CountdownTarget(
        title: "Örnek: Dönem Sonu Sınavı",
        daysLeft: 12,
        dateLabel: "Örnek veri"
    )
}

enum CountdownState {
    case sample(CountdownTarget)
    case event(CountdownTarget)
    case empty
    case failed(String)

    var isSample: Bool {
        if case .sample = self { return true }
        return false
    }

    var target: CountdownTarget? {
        switch self {
        case .sample(let t), .event(let t): return t
        case .empty, .failed: return nil
        }
    }
}

struct CountdownEntry: TimelineEntry {
    let date: Date
    let keyword: String?
    let state: CountdownState

    static func sample(keyword: String? = nil) -> CountdownEntry {
        CountdownEntry(date: Date(), keyword: keyword, state: .sample(.sample))
    }
}

// MARK: - Provider

struct CountdownProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CountdownEntry {
        .sample()
    }

    func snapshot(for configuration: CountdownConfigIntent, in context: Context) async -> CountdownEntry {
        if context.isPreview {
            return .sample(keyword: configuration.keyword)
        }
        return await makeEntry(for: configuration)
    }

    func timeline(for configuration: CountdownConfigIntent, in context: Context) async -> Timeline<CountdownEntry> {
        let entry = await makeEntry(for: configuration)
        let next = Date().addingTimeInterval(30 * 60)
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func makeEntry(for configuration: CountdownConfigIntent) async -> CountdownEntry {
        let url = configuration.serverURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let token = configuration.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawKeyword = configuration.keyword?.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyword = (rawKeyword?.isEmpty == false) ? rawKeyword : nil

        guard !url.isEmpty, !token.isEmpty else {
            return .sample(keyword: keyword)
        }

        let now = Date()
        let cal = PlanDateHelper.istanbulCalendar
        let todayStart = cal.startOfDay(for: now)
        let endDay = cal.date(byAdding: .day, value: 60, to: todayStart)
            ?? todayStart.addingTimeInterval(60 * 86_400)

        let fromYMD = PlanDateHelper.yyyyMMdd(from: todayStart)
        let toYMD = PlanDateHelper.yyyyMMdd(from: endDay)

        do {
            let items = try await PlanAPI.fetchCalendar(
                serverURL: url,
                token: token,
                from: fromYMD,
                to: toYMD
            )

            struct Candidate {
                let title: String
                let dayStart: Date
                let sortInstant: Date
            }

            var matches: [Candidate] = []
            for item in items {
                // Event items only.
                guard item.kind == .event, !item.done else { continue }

                if let kw = keyword, !PlanDateHelper.turkishContains(item.title, keyword: kw) {
                    continue
                }

                guard let dayStart = PlanDateHelper.resolvedDayStart(for: item),
                      dayStart >= todayStart,
                      dayStart <= endDay else {
                    continue
                }

                let startDate = PlanDateHelper.resolvedStartDate(for: item)
                if !item.allDay, let s = startDate {
                    let effectiveEnd = PlanDateHelper.resolvedEndDate(for: item) ?? s
                    if effectiveEnd < now {
                        continue
                    }
                }

                matches.append(
                    Candidate(
                        title: item.title,
                        dayStart: dayStart,
                        sortInstant: startDate ?? dayStart
                    )
                )
            }

            matches.sort { lhs, rhs in
                if lhs.dayStart != rhs.dayStart {
                    return lhs.dayStart < rhs.dayStart
                }
                return lhs.sortInstant < rhs.sortInstant
            }

            guard let nextEvent = matches.first else {
                return CountdownEntry(date: now, keyword: keyword, state: .empty)
            }

            let daysLeft = max(
                0,
                cal.dateComponents([.day], from: todayStart, to: nextEvent.dayStart).day ?? 0
            )
            let target = CountdownTarget(
                title: nextEvent.title,
                daysLeft: daysLeft,
                dateLabel: PlanDateHelper.formatShortTurkishDate(nextEvent.dayStart)
            )
            return CountdownEntry(date: now, keyword: keyword, state: .event(target))
        } catch let error as PlanAPIError {
            return CountdownEntry(date: now, keyword: keyword, state: .failed(error.shortMessage))
        } catch {
            return CountdownEntry(date: now, keyword: keyword, state: .failed("Bilinmeyen hata"))
        }
    }
}

// MARK: - Widget

struct CountdownWidget: Widget {
    let kind = "CountdownWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: CountdownConfigIntent.self, provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
        }
        .configurationDisplayName("Geri Sayım")
        .description("Önümüzdeki 60 gündeki bir sonraki etkinliğe kalan gün sayısını gösterir.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}

// MARK: - Views

struct CountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CountdownEntry

    var body: some View {
        content
            .containerBackground(for: .widget) {
                switch family {
                case .accessoryCircular, .accessoryRectangular:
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
        case .accessoryCircular:
            CountdownCircularView(entry: entry)
        case .accessoryRectangular:
            CountdownRectangularView(entry: entry)
        default:
            CountdownSmallView(entry: entry)
        }
    }
}

private struct CountdownCircularView: View {
    let entry: CountdownEntry

    var body: some View {
        if let target = entry.state.target {
            VStack(spacing: 0) {
                Text("\(target.daysLeft)")
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .widgetAccentable()
                Text("gün")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(target.title)
                    .font(.system(size: 9, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 4)
            }
        } else if case .failed = entry.state {
            VStack(spacing: 2) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.caption)
                Text("Hata")
                    .font(.caption2)
            }
        } else {
            VStack(spacing: 2) {
                Image(systemName: "calendar")
                    .font(.caption)
                Text("Yok")
                    .font(.caption2)
            }
        }
    }
}

private struct CountdownRectangularView: View {
    let entry: CountdownEntry

    var body: some View {
        if let target = entry.state.target {
            HStack(spacing: 8) {
                VStack(spacing: 0) {
                    Text("\(target.daysLeft)")
                        .font(.title2.bold())
                        .monospacedDigit()
                        .widgetAccentable()
                    Text("gün")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    if entry.state.isSample {
                        Text("Örnek")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } else if let kw = entry.keyword {
                        Text(kw)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(target.title)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Text(target.daysLeft == 0 ? "Bugün" : target.dateLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if case .failed(let message) = entry.state {
            VStack(alignment: .leading, spacing: 1) {
                Label("Hata", systemImage: "exclamationmark.triangle")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                Text(message)
                    .font(.caption)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.keyword ?? "Geri Sayım")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                    .lineLimit(1)
                Text("Yaklaşan etkinlik yok")
                    .font(.caption)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CountdownSmallView: View {
    let entry: CountdownEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "hourglass")
                Text(headerTitle)
                    .lineLimit(1)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            if let target = entry.state.target {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(target.daysLeft)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.blue)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(target.daysLeft == 0 ? "gün (bugün)" : "gün kaldı")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Text(target.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                Text(target.dateLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if case .failed(let message) = entry.state {
                Spacer(minLength: 0)
                Label("Hata", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.footnote)
                    .lineLimit(2)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                Image(systemName: "calendar")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(emptyMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var headerTitle: String {
        if entry.state.isSample { return "Örnek" }
        if let kw = entry.keyword { return kw }
        return "Geri Sayım"
    }

    private var emptyMessage: String {
        if let kw = entry.keyword {
            return "\"\(kw)\" için 60 günde etkinlik yok"
        }
        return "60 gün içinde etkinlik yok"
    }
}

// MARK: - Previews

#Preview(as: .systemSmall) {
    CountdownWidget()
} timeline: {
    CountdownEntry.sample()
    CountdownEntry(date: .now, keyword: "sınav", state: .empty)
}

#Preview(as: .accessoryCircular) {
    CountdownWidget()
} timeline: {
    CountdownEntry.sample()
}

#Preview(as: .accessoryRectangular) {
    CountdownWidget()
} timeline: {
    CountdownEntry.sample()
}
