import SwiftUI

/// Why another app shows a variable font's default style alone.
enum VariableFontNote {
    static let text: LocalizedStringKey = """
        This is a variable font. Other apps get only its default style: a profile can't install its other named \
        styles, like Bold, as fonts of their own. Typecask shows them all.
        """
}

/// What installing a family for every app takes, before Safari is sent the profile: iOS installs a font that isn't
/// an app's own only from a configuration profile, which Settings installs.
struct ProfileInstallSheet: View {
    let family: PersonalFamily
    let download: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("""
                        iOS lets an app install fonts for every app only from its own catalog. A font you add \
                        yourself installs through a configuration profile instead: Safari downloads it, and you \
                        install it in Settings.
                        """)
                    ProfileInstallSteps(name: family.name, from: 1)
                    if family.isVariable {
                        Text(VariableFontNote.text)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaBar(edge: .bottom) {
                Button(action: download) {
                    Label("Download Profile", systemImage: "arrow.down.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding()
                .accessibilityIdentifier("downloadProfile")
            }
            .navigationTitle("Install \(family.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// The steps from Safari to Settings and back, numbered, from the step given: a profile already downloaded starts
/// at Settings.
struct ProfileInstallSteps: View {
    let name: String
    let from: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(steps.enumerated()).dropFirst(from - 1), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1).")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Text(step)
                }
                .accessibilityElement(children: .combine)
            }
            Text("""
                Settings deletes a downloaded profile it hasn't installed after about eight minutes. If it's gone, \
                download it again.
                """)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var steps: [LocalizedStringKey] {
        [
            "Tap Download Profile. When Safari asks to download a configuration profile, tap Allow, then Close.",
            "Open Settings › General › VPN & Device Management.",
            "Under Downloaded Profile, tap \(name).",
            """
            Tap Install, enter your passcode, and tap Install again. Settings says the profile isn't signed; \
            that's expected for one Typecask makes.
            """,
            "Tap Done, and come back to Typecask, which then shows the font as installed."
        ]
    }
}
