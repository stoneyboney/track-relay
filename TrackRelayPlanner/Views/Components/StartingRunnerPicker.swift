import SwiftUI

/// Two role-colored capsule buttons for choosing who starts. Selection is
/// never color-only: the chosen option also gets a checkmark and bold text.
struct StartingRunnerPicker: View {
    let runnerA: Runner
    let runnerB: Runner
    @Binding var selection: UUID

    var body: some View {
        HStack(spacing: 10) {
            option(for: runnerA, role: .you)
            option(for: runnerB, role: .wife)
        }
    }

    private func option(for runner: Runner, role: RunnerRole) -> some View {
        let isSelected = selection == runner.id
        return Button {
            selection = runner.id
        } label: {
            HStack(spacing: 6) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                }
                Text(runner.name)
            }
            .font(Theme.body(.subheadline, weight: isSelected ? .bold : .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(isSelected ? role.mid : Theme.sand, in: Capsule())
            .overlay(
                Capsule().stroke(role.accent, lineWidth: isSelected ? 0 : 1.5)
            )
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
