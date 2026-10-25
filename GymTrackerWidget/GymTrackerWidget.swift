import SwiftUI
import SwiftData
import WidgetKit
import AppIntents

@main
struct GymTrackerWidgetBundle: WidgetBundle {
    var body: some Widget {
        GymTrackerWidget()
    }
}

struct GymTrackerWidget: Widget {
    let kind = "GymTrackerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            GymWidgetView(entry: entry)
        }
        .configurationDisplayName("Gym Tracker")
        .description("See what's up next and log today's Leg, Push or Pull with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Timeline

struct GymEntry: TimelineEntry {
    let date: Date
    let byDay: [String: WorkoutType]

    var today: String { Day.key(date) }
    var todayType: WorkoutType? { byDay[today] }
    var upNext: WorkoutType { WorkoutStore.upNext(byDay, today: today)?.next ?? .push }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> GymEntry {
        GymEntry(date: .now, byDay: sample())
    }

    func getSnapshot(in context: Context, completion: @escaping (GymEntry) -> Void) {
        let entry = load()
        // The widget gallery shows example days when there is no history yet.
        completion(context.isPreview && entry.byDay.isEmpty ? placeholder(in: context) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GymEntry>) -> Void) {
        // Refresh at midnight so "today" rolls over; taps and app edits reload it sooner.
        let midnight = Calendar.current.startOfDay(for: Day.addDays(1, to: .now))
        completion(Timeline(entries: [load()], policy: .after(midnight)))
    }

    private func load() -> GymEntry {
        let context = ModelContext(WorkoutStore.shared)
        return GymEntry(date: .now, byDay: (try? WorkoutStore.byDay(in: context)) ?? [:])
    }

    private func sample() -> [String: WorkoutType] {
        let types: [WorkoutType] = [.push, .pull, .leg]
        var result: [String: WorkoutType] = [:]
        for (i, offset) in [1, 2, 4, 5, 6].enumerated() {
            result[Day.key(Day.addDays(-offset, to: .now))] = types[i % 3]
        }
        return result
    }
}

// MARK: - Views

struct GymWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GymEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: SmallView(entry: entry)
            case .systemMedium: MediumView(entry: entry)
            default: LargeView(entry: entry)
            }
        }
        .containerBackground(for: .widget) { Color.gymCard }
    }
}

private struct SmallView: View {
    let entry: GymEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("GYM")
                .font(.caption.weight(.heavy))
                .fontWidth(.condensed)
                .foregroundStyle(.secondary)

            if let done = entry.todayType {
                Text(done.label)
                    .font(.system(size: 32, weight: .heavy))
                    .fontWidth(.condensed)
                    .foregroundStyle(done.color)
                Text("Logged today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button(intent: LogWorkoutIntent(type: done)) {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.gray)
            } else {
                Text("Rest day")
                    .font(.system(size: 28, weight: .heavy))
                    .fontWidth(.condensed)
                Text("Up next: \(entry.upNext.label)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button(intent: LogWorkoutIntent(type: entry.upNext)) {
                    Text("Log \(entry.upNext.label)")
                        .bold()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(entry.upNext.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MediumView: View {
    let entry: GymEntry

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("GYM TRACKER")
                    .font(.caption.weight(.heavy))
                    .fontWidth(.condensed)
                    .foregroundStyle(.secondary)
                let total = WorkoutStore.counts(entry.byDay, inMonthOf: entry.date).values.reduce(0, +)
                Text("\(total)")
                    .font(.system(size: 34, weight: .heavy))
                    .fontWidth(.condensed)
                    .monospacedDigit()
                + Text(" this month").font(.caption).foregroundColor(.secondary)
                Spacer(minLength: 0)
                LastSevenDays(entry: entry)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TypeButtons(entry: entry, axis: .vertical)
                .frame(width: 118)
        }
    }
}

private struct LargeView: View {
    let entry: GymEntry
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date.formatted(.dateTime.month(.wide)).uppercased())
                    .font(.system(size: 22, weight: .heavy))
                    .fontWidth(.condensed)
                Spacer()
                Text("Up next: \(entry.upNext.label)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(entry.upNext.color)
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Day.weekdayHeaders, id: \.self) { name in
                    Text(String(name.prefix(1)))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(Day.monthGrid(entry.date).enumerated()), id: \.offset) { _, date in
                    if let date {
                        let key = Day.key(date)
                        let type = entry.byDay[key]
                        RoundedRectangle(cornerRadius: 6)
                            .fill(type?.color.opacity(0.18) ?? Color.gymSoft)
                            .frame(height: 26)
                            .overlay {
                                Text("\(Calendar.current.component(.day, from: date))")
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(type?.color ?? (key > entry.today ? Color.secondary : Color.primary))
                            }
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(key == entry.today ? Color.primary : .clear, lineWidth: 1)
                            }
                    } else {
                        Color.clear.frame(height: 26)
                    }
                }
            }

            Spacer(minLength: 0)
            TypeButtons(entry: entry, axis: .horizontal)
        }
    }
}

/// Dots for the last seven days, oldest on the left.
private struct LastSevenDays: View {
    let entry: GymEntry

    var body: some View {
        HStack(spacing: 5) {
            ForEach((0..<7).reversed(), id: \.self) { back in
                let date = Day.addDays(-back, to: entry.date)
                let type = entry.byDay[Day.key(date)]
                VStack(spacing: 3) {
                    Circle()
                        .fill(type?.color ?? Color.gymSoft)
                        .frame(width: 14, height: 14)
                    Text(date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(back == 0 ? .primary : .secondary)
                }
            }
        }
    }
}

/// One button per type. The one logged today shows a checkmark; tapping it again clears today.
private struct TypeButtons: View {
    let entry: GymEntry
    let axis: Axis

    var body: some View {
        let layout = axis == .vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            ForEach(WorkoutType.allCases, id: \.self) { type in
                let isLogged = entry.todayType == type
                Button(intent: LogWorkoutIntent(type: type)) {
                    HStack(spacing: 4) {
                        Text(type.label).bold()
                        if isLogged {
                            Image(systemName: "checkmark")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(type.color)
                .background(isLogged ? type.color.opacity(0.18) : .clear, in: Capsule())
            }
        }
    }
}

#Preview(as: .systemMedium) {
    GymTrackerWidget()
} timeline: {
    GymEntry(date: .now, byDay: [Day.key(Day.addDays(-1, to: .now)): .push, Day.key(.now): .pull])
}
