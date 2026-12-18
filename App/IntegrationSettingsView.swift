import SwiftUI

/// Services Mantle may connect to. None are available yet.
private enum AppIntegration: String, CaseIterable, Identifiable {
    case asana, slack, discord

    var id: Self { self }

    var name: String { rawValue.capitalized }

    var symbolName: String {
        switch self {
        case .asana: "checklist"
        case .slack: "number"
        case .discord: "phone"
        }
    }

    var purpose: LocalizedStringKey {
        switch self {
        case .asana: "Tasks due today"
        case .slack: "Mentions and direct messages"
        case .discord: "Ongoing calls"
        }
    }
}

struct IntegrationSettingsView: View {
    var body: some View {
        Form {
            Section {
                ForEach(AppIntegration.allCases) { integration in
                    LabeledContent {
                        Text("Not Available Yet")
                    } label: {
                        Label {
                            Text(verbatim: integration.name)
                            Text(integration.purpose)
                        } icon: {
                            Image(systemName: integration.symbolName)
                        }
                    }
                }
            } footer: {
                Text("Integrations will be optional and stay off until you connect them.")
            }
        }
        .formStyle(.grouped)
    }
}
