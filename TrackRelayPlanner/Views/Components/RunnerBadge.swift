import SwiftUI

struct RunnerBadge: View {
    let runner: Runner
    let role: RunnerRole

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(role.accent)
                .frame(width: 10, height: 10)
            Text(runner.name)
                .font(Theme.body(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(role.soft, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(runner.name), \(role.label)")
    }
}
