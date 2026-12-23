import SpacedOutCore
import SwiftUI

/// Adaptive insights for the History window (Phase 7).
/// Recorded facts and optional suggestions are shown in separate groups, and every omission is explained.
struct AdaptiveInsightsView: View {
    let report: AdaptiveInsightsReport
    @Binding var window: InsightWindow
    let scheme: ColorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Insight window", selection: $window) {
                ForEach(InsightWindow.allCases, id: \.self) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)
            .accessibilityLabel("Insight window")

            Text(report.coverage.summary)
                .font(.system(size: 11))
                .foregroundStyle(SpacedTheme.inkSecondary(for: scheme))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Coverage. \(report.coverage.summary)")

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    group(
                        heading: "Recorded facts",
                        detail: "Summaries of reminders recorded in this app. They are not estimates.",
                        evaluations: report.observations
                    )
                    group(
                        heading: "Suggestions",
                        detail: "Optional. Each one explains why it appears and changes nothing.",
                        evaluations: report.suggestions
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 280)
        }
        .padding(.top, 6)
    }

    private func group(heading: String, detail: String, evaluations: [InsightEvaluation]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(heading)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SpacedTheme.inkPrimary(for: scheme))
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(SpacedTheme.inkSecondary(for: scheme))
            ForEach(evaluations) { evaluation in
                row(evaluation)
            }
        }
    }

    @ViewBuilder
    private func row(_ evaluation: InsightEvaluation) -> some View {
        switch evaluation {
        case let .shown(result):
            let kind = result.role == .suggestion ? "Suggestion" : "Recorded fact"
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(result.title)
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(result.value)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                Text(result.explanation)
                    .font(.system(size: 11))
                    .foregroundStyle(SpacedTheme.inkSecondary(for: scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(SpacedTheme.inkPrimary(for: scheme))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(kind). \(result.title): \(result.value). \(result.explanation)")
        case let .suppressed(category, reason):
            VStack(alignment: .leading, spacing: 3) {
                Text(category.title)
                    .font(.system(size: 12, weight: .medium))
                Text(reason.headline)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SpacedTheme.inkSecondary(for: scheme))
                Text(reason.message)
                    .font(.system(size: 11))
                    .foregroundStyle(SpacedTheme.inkSecondary(for: scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(SpacedTheme.inkPrimary(for: scheme))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(category.title). \(reason.headline). \(reason.message)")
        }
    }
}
