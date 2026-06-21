import ActivityKit
import SwiftUI
import WidgetKit

struct MirrorLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MirrorActivityAttributes.self) { context in
            MirrorLockScreenActivityView(context: context)
                .activityBackgroundTint(.white.opacity(0.92))
                .activitySystemActionForegroundColor(.black.opacity(0.52))
                .widgetURL(context.primaryURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    WeatherReadout(
                        temperatureText: context.state.temperatureText,
                        symbolName: context.state.weatherSymbolName,
                        iconSize: 24,
                        textSize: 28
                    )
                }
            } compactLeading: {
                Image(systemName: context.state.weatherSymbolName)
                    .font(.caption.weight(.semibold))
            } compactTrailing: {
                Text(context.state.temperatureText)
                    .font(.caption2.weight(.semibold))
            } minimal: {
                Image(systemName: context.state.weatherSymbolName)
                    .font(.caption2.weight(.semibold))
            }
            .widgetURL(context.primaryURL)
        }
    }
}

private struct MirrorLockScreenActivityView: View {
    let context: ActivityViewContext<MirrorActivityAttributes>

    var body: some View {
        ZStack {
            MirrorActivityBackground()

            WeatherReadout(
                temperatureText: context.state.temperatureText,
                symbolName: context.state.weatherSymbolName,
                iconSize: 42,
                textSize: 44
            )
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
        }
    }
}

private struct MirrorActivityBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.98),
                        Color(red: 0.94, green: 0.95, blue: 0.95).opacity(0.92)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                StaticWavyLines()
                    .stroke(.black.opacity(0.07), lineWidth: 0.8)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
    }
}

private struct WeatherReadout: View {
    let temperatureText: String
    let symbolName: String
    let iconSize: CGFloat
    let textSize: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: iconSize, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.black.opacity(0.62))

            Text(temperatureText)
                .font(.system(size: textSize, weight: .semibold))
                .foregroundStyle(.black.opacity(0.68))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

private extension ActivityViewContext where Attributes == MirrorActivityAttributes {
    var primaryURL: URL {
        MirrorDeepLink.wakeURL()
    }
}
