import SwiftUI

@main
struct ExampleApp: App {
    @StateObject private var model = ExampleModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("-autorun") {
                        model.autorun()
                    } else {
                        model.refresh()
                    }
                }
        }
    }
}

struct ContentView: View {
    @ObservedObject var model: ExampleModel

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Amplitude"), footer: Text(model.status)) {
                    action("Track \"Plan Selected\"", id: "track.plan", model.trackPlanSelected)
                    action("Track \"debug_noise\" (excluded)", id: "track.noise", model.trackDebugNoise)
                    action("Identify: set plan", id: "identify.plan", model.identifyPlan)
                    action("Set user id \"user-A\"", id: "user.set", model.setUserA)
                    action("Reset (log out)", id: "user.reset", model.reset)
                }
                Section(header: refreshHeader) {
                    if model.recentEvents.isEmpty {
                        Text("No events yet").foregroundColor(.secondary)
                    }
                    ForEach(model.recentEvents) { event in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.name).font(.system(.body, design: .monospaced))
                            Text(event.details).font(.caption).foregroundColor(.secondary)
                        }
                        .accessibilityIdentifier("recent.\(event.name)")
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Amply + Amplitude")
        }
    }

    private var refreshHeader: some View {
        HStack {
            Text("Reached Amply")
            Spacer()
            Button("Refresh") { model.refresh() }.accessibilityIdentifier("recent.refresh")
        }
    }

    private func action(_ title: String, id: String, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run).accessibilityIdentifier(id)
    }
}
