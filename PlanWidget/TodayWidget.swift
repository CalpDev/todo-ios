import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Models & Entry

struct TodayDisplayItem: Identifiable, Hashable {
    let id: String
    let kind: CalendarItem.Kind
    let title: String
    let isAllDay: Bool
    let timeText: String
    let conflict: Bool
}

enum TodayState {
    case sample([TodayDisplayItem])
    case loaded([TodayDisplayItem])
    case failed(String)

    var isSample: Bool {
        if case .sample = self { return true }
        return false
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let dateBadge: String
    let state: TodayState

    static func sample(now: Date = Date()) -> TodayEntry {
        let items: [TodayDisplayItem] = [
            TodayDisplayItem(
                id: "s0",
                kind: .event,
                title: "Örnek: Sprint planlama günü",
                isAllDay: true,
                timeText: "Tüm gün",
                conflict: false
            ),
            TodayDisplayItem(
                id: "s1",
                kind: .event,
                title: "Ekip toplantısı",
                isAllDay: false,
                timeText: "11:00",
                conflict: false
            ),
            TodayDisplayItem(
                id: "s2",
                kind: .taskBlock,
                title: "Tasarım incelemesi",
                isAllDay: false,
                timeText: "14:30",
                conflict: false
            ),
            TodayDisplayItem(
                id: "s3",
                kind: .taskDue,
                title: "Haftalık raporu gönder",
                isAllDay: false,
                timeText: "17:00",
                conflict: false
            ),
            TodayDisplayItem(
                id: "s4",
                kind: .event,
                title: "Kod değerlendirmesi",
                isAllDay: false,
                timeText: "18:00",
                conflict: false
            )
        ]
        return TodayEntry(
            date: now,
            dateBadge: PlanDateHelper.formatShortTurkishDate(now),
            state: .sample(items)
        )
    }
}

// MARK: - Provider

private struct ResolvedTodayCandidate {
    let index: Int
    let item: CalendarItem
    let isAllDay: Bool
    let startDate: Date?
    let timeText: String
}

struct TodayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        .sample()
    }

    func snapshot(for configuration: TodayConfigIntent, in context: Context) async -> TodayEntry {
        if context.isPreview { return .sample() }
        let entries = await makeTimelineEntries(for: configuration)
        return entries.first ?? .sample()
    }

    func timeline(for configuration: TodayConfigIntent, in context: Context) async -> Timeline<TodayEntry> {
        let now = Date()
        let entries = await makeTimelineEntries(for: configuration, now: now)
        let nextRefresh = now.addingTimeInterval(30 * 60)
        return Timeline(entries: entries, policy: .after(nextRefresh))
    }

    private func makeTimelineEntries(
        for configuration: TodayConfigIntent,
        now: Date = Date()
    ) async -> [TodayEntry] {
        let url = configuration.serverURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let token = configuration.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let badge = PlanDateHelper.formatShortTurkishDate(now)

        guard !url.isEmpty, !token.isEmpty else {
            return [.sample(now: now)]
        }

        let todayYMD = PlanDateHelper.yyyyMMdd(from: now)

        do {
            let rawItems = try await PlanAPI.fetchCalendar(
                serverURL: url,
                token: token,
                from: todayYMD,
                to: todayYMD
            )

            var candidates: [ResolvedTodayCandidate] = []
            for (idx, item) in rawItems.enumerated() where !item.done {
                if let resolvedDay = PlanDateHelper.resolvedDayStart(for: item, defaultDayYMD: todayYMD),
                   PlanDateHelper.yyyyMMdd(from: resolvedDay) != todayYMD {
                    continue
                }

                let startDate = PlanDateHelper.resolvedStartDate(for: item, defaultDayYMD: todayYMD)
                let allDay = item.allDay || (startDate == nil)
                let timeLabel: String
                if allDay {
                    timeLabel = "Tüm gün"
                } else if let s = startDate {
                    timeLabel = PlanDateHelper.formatHHmm(s)
                } else {
                    timeLabel = item.time ?? ""
                }

                candidates.append(
                    ResolvedTodayCandidate(
                        index: idx,
                        item: item,
                        isAllDay: allDay,
                        startDate: startDate,
                        timeText: timeLabel
                    )
                )
            }

            // Build timeline entries for `now` plus the start times of coming items today.
            let futureStarts = Array(
                Set(
                    candidates.compactMap { candidate -> Date? in
                        guard !candidate.isAllDay, let s = candidate.startDate, s > now else {
                            return nil
                        }
                        return s
                    }
                )
            )
            .sorted()
            .prefix(32)

            let entryDates: [Date] = [now] + Array(futureStarts)
            return entryDates.map { entryDate in
                let displayItems = Self.aheadItems(from: candidates, at: entryDate)
                return TodayEntry(
                    date: entryDate,
                    dateBadge: badge,
                    state: .loaded(displayItems)
                )
            }
        } catch let error as PlanAPIError {
            return [TodayEntry(date: now, dateBadge: badge, state: .failed(error.shortMessage))]
        } catch {
            return [TodayEntry(date: now, dateBadge: badge, state: .failed("Bilinmeyen hata"))]
        }
    }

    private static func aheadItems(
        from candidates: [ResolvedTodayCandidate],
        at referenceDate: Date
    ) -> [TodayDisplayItem] {
        // All-day items first, followed by timed items still ahead (`startDate > referenceDate`).
        let allDay = candidates
            .filter { $0.isAllDay }
            .sorted { $0.index < $1.index }

        let comingTimed = candidates
            .filter { !$0.isAllDay && ($0.startDate ?? .distantPast) > referenceDate }
            .sorted { lhs, rhs in
                let lDate = lhs.startDate ?? .distantFuture
                let rDate = rhs.startDate ?? .distantFuture
                if lDate != rDate { return lDate < rDate }
                return lhs.index < rhs.index
            }

        return (allDay + comingTimed).map { c in
            TodayDisplayItem(
                id: "\(c.index)-\(c.item.rawType)-\(c.item.title)",
                kind: c.item.kind,
                title: c.item.title,
                isAllDay: c.isAllDay,
                timeText: c.timeText,
                conflict: c.item.conflict
            )
        }
    }
}

// MARK: - Widget

struct TodayWidget: Widget {
    let kind = "TodayWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TodayConfigIntent.self, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Bugün")
        .description("Bugün kalan tüm gün ve saatli etkinlik/görevleri listeler.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Views

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    private var maxVisibleRows: Int {
        family == .systemLarge ? 8 : 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            header

            switch entry.state {
            case .sample(let items), .loaded(let items):
                if items.isEmpty {
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Bugün için kalan öğe yok")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                } else {
                    let visible = Array(items.prefix(maxVisibleRows))
                    let remaining = items.count - visible.count

                    VStack(alignment: .leading, spacing: family == .systemLarge ? 6 : 4) {
                        ForEach(visible) { item in
                            TodayRowView(item: item)
                        }
                    }

                    if remaining > 0 {
                        Text("+\(remaining) daha")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)
                }

            case .failed(let message):
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Label("Hata", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.footnote)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [Color.blue.opacity(0.16), Color.blue.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                Text(entry.state.isSample ? "Bugün · Örnek" : "Bugün")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            Spacer(minLength: 4)

            Text(entry.dateBadge)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

private struct TodayRowView: View {
    let item: TodayDisplayItem

    var body: some View {
        HStack(spacing: 6) {
            Text(item.timeText)
                .font(.caption2.weight(item.isAllDay ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(item.isAllDay ? .blue : .secondary)
                .frame(width: 48, alignment: .leading)
                .lineLimit(1)

            Image(systemName: iconName)
                .font(.caption2)
                .foregroundStyle(iconColor)
                .frame(width: 12)

            Text(item.title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if item.conflict {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    private var iconName: String {
        switch item.kind {
        case .event: return "calendar.circle.fill"
        case .taskBlock: return "clock.fill"
        case .taskDue: return "flag.fill"
        case .other: return "circle.fill"
        }
    }

    private var iconColor: Color {
        switch item.kind {
        case .event: return .blue
        case .taskBlock: return .teal
        case .taskDue: return .orange
        case .other: return .secondary
        }
    }
}

// MARK: - Previews

#Preview(as: .systemMedium) {
    TodayWidget()
} timeline: {
    TodayEntry.sample()
}

#Preview(as: .systemLarge) {
    TodayWidget()
} timeline: {
    TodayEntry.sample()
}
