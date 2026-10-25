import SwiftUI
import SwiftData
import WidgetKit

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query private var workouts: [Workout]

    @State private var month = Day.startOfMonth(.now)
    @State private var selected = Day.key(.now)
    @State private var picked: WorkoutType = .push
    @State private var errorText: String?

    private var byDay: [String: WorkoutType] { WorkoutStore.latestByDay(workouts) }

    var body: some View {
        let data = byDay
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(data)
                StatsRow(counts: WorkoutStore.counts(data, inMonthOf: month))
                MonthCard(month: $month, selected: $selected, byDay: data)
                editor(data)
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color.gymBackground.ignoresSafeArea())
        .onAppear {
            WorkoutStore.importWebsiteLogOnce(in: context)
            syncPicker(byDay)
        }
        .onChange(of: selected) { syncPicker(byDay) }
        // Covers changes that arrive from iCloud while the app is open.
        .onChange(of: data) { WidgetCenter.shared.reloadAllTimelines() }
    }

    // MARK: Sections

    private func header(_ data: [String: WorkoutType]) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: -6) {
                Text("GYM")
                Text("TRACKER").foregroundStyle(.secondary)
            }
            .font(.system(size: 40, weight: .heavy))
            .fontWidth(.condensed)

            Spacer()

            if let up = WorkoutStore.upNext(data) {
                HStack(spacing: 6) {
                    Text("Last: \(up.last.label) · Up next:")
                        .foregroundStyle(.secondary)
                    Circle().fill(up.next.color).frame(width: 8, height: 8)
                    Text(up.next.label).bold()
                }
                .font(.footnote)
            } else {
                Text("No workouts yet. Tap a day to log one.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func editor(_ data: [String: WorkoutType]) -> some View {
        let current = data[selected]
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title(for: selected)).font(.headline)
                Text(current.map { "Logged: \($0.label)" } ?? "Nothing logged for this day")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Picker("Workout type", selection: $picked) {
                ForEach(WorkoutType.allCases, id: \.self) { type in
                    Text("\(type.label) (\(type.muscles))").tag(type)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Button(current == nil ? "Log workout" : "Update") { save(picked) }
                    .buttonStyle(.borderedProminent)
                    .tint(picked.color)
                if current != nil {
                    Button("Remove", role: .destructive) { save(nil) }
                        .buttonStyle(.bordered)
                }
            }
            .controlSize(.large)

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: Actions

    private func save(_ type: WorkoutType?) {
        do {
            try WorkoutStore.set(type, on: selected, in: context)
            errorText = nil
        } catch {
            errorText = "Couldn't save: \(error.localizedDescription)"
        }
    }

    /// Show the logged type, or suggest the next one in the rotation.
    private func syncPicker(_ data: [String: WorkoutType]) {
        picked = data[selected] ?? WorkoutStore.upNext(data)?.next ?? .push
    }

    private func title(for key: String) -> String {
        guard let date = Day.date(key) else { return key }
        let text = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return key == Day.key(.now) ? "\(text) · Today" : text
    }
}

// MARK: - Stats

struct StatsRow: View {
    let counts: [WorkoutType: Int]

    var body: some View {
        HStack(spacing: 8) {
            tile(value: counts.values.reduce(0, +), label: "This month", color: .primary)
            ForEach(WorkoutType.allCases, id: \.self) { type in
                tile(value: counts[type] ?? 0, label: type.label, color: type.color)
            }
        }
    }

    private func tile(value: Int, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)")
                .font(.system(size: 28, weight: .bold))
                .fontWidth(.condensed)
                .monospacedDigit()
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 10)
    }
}

// MARK: - Calendar

struct MonthCard: View {
    @Binding var month: Date
    @Binding var selected: String
    let byDay: [String: WorkoutType]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    var body: some View {
        let today = Day.key(.now)
        VStack(spacing: 12) {
            HStack {
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 24, weight: .bold))
                    .fontWidth(.condensed)
                Spacer()
                Button("Today") {
                    month = Day.startOfMonth(.now)
                    selected = today
                }
                Button { month = Day.addMonths(-1, to: month) } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Previous month")
                Button { month = Day.addMonths(1, to: month) } label: {
                    Image(systemName: "chevron.right")
                }
                .accessibilityLabel("Next month")
            }
            .buttonStyle(.bordered)

            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Day.weekdayHeaders, id: \.self) { name in
                    Text(name.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(Day.monthGrid(month).enumerated()), id: \.offset) { _, date in
                    if let date {
                        let key = Day.key(date)
                        DayCell(date: date,
                                type: byDay[key],
                                isToday: key == today,
                                isFuture: key > today,
                                isSelected: key == selected) {
                            selected = key
                        }
                    } else {
                        Color.clear.aspectRatio(1, contentMode: .fit)
                    }
                }
            }

            HStack(spacing: 14) {
                ForEach(WorkoutType.allCases, id: \.self) { type in
                    HStack(spacing: 6) {
                        Circle().fill(type.color).frame(width: 9, height: 9)
                        Text(type.label)
                    }
                }
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .card()
    }
}

struct DayCell: View {
    let date: Date
    let type: WorkoutType?
    let isToday: Bool
    let isFuture: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 9)
                .fill(type.map { $0.color.opacity(0.16) } ?? Color.gymSoft)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    VStack(spacing: 1) {
                        Text("\(Calendar.current.component(.day, from: date))")
                            .font(.system(size: 17, weight: .semibold))
                            .fontWidth(.condensed)
                            .monospacedDigit()
                        if let type {
                            Text(type.label.uppercased())
                                .font(.system(size: 9, weight: .bold))
                        }
                    }
                    .foregroundStyle(type?.color ?? (isFuture ? Color.secondary : Color.primary))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(isToday ? Color.primary : .clear, lineWidth: 1)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 11)
                        .inset(by: -3)
                        .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date.formatted(.dateTime.month(.wide).day())), \(type?.label ?? "rest day")")
    }
}

// MARK: - Card style

private extension View {
    func card(radius: CGFloat = 14) -> some View {
        background(Color.gymCard, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Color.gymLine))
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Workout.self, inMemory: true)
}
