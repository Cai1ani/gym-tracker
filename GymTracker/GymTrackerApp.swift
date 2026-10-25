import SwiftUI
import SwiftData

@main
struct GymTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(WorkoutStore.shared)
        #if os(macOS)
        .defaultSize(width: 480, height: 820)
        #endif
    }
}
