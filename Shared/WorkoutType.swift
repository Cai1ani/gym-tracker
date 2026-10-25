import SwiftUI
import AppIntents

/// The three days of a push / pull / legs split.
enum WorkoutType: String, CaseIterable, Codable, Hashable, AppEnum {
    case leg, push, pull

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Workout Type"
    static var caseDisplayRepresentations: [WorkoutType: DisplayRepresentation] = [
        .leg: "Leg",
        .push: "Push",
        .pull: "Pull",
    ]

    var label: String {
        switch self {
        case .leg: "Leg"
        case .push: "Push"
        case .pull: "Pull"
        }
    }

    var muscles: String {
        switch self {
        case .leg: "quads / hamstrings / glutes"
        case .push: "chest / shoulders / triceps"
        case .pull: "back / biceps"
        }
    }

    /// Push → Pull → Leg → Push …
    var next: WorkoutType {
        switch self {
        case .push: .pull
        case .pull: .leg
        case .leg: .push
        }
    }

    var color: Color {
        switch self {
        case .leg: Color(light: 0x2F5BD3, dark: 0x6F93FF)
        case .push: Color(light: 0xE0473B, dark: 0xFF7468)
        case .pull: Color(light: 0x16946F, dark: 0x3FCF9F)
        }
    }
}
