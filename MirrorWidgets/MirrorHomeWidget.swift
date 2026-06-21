import SwiftUI
import WidgetKit

struct MirrorPromptEntry: TimelineEntry {
    let date: Date
    let prompt: PromptItem
    let period: MirrorPeriod
}

struct MirrorHomeTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> MirrorPromptEntry {
        let prompt = MirrorPromptStore.scheduledPrompt()
        return MirrorPromptEntry(date: Date(), prompt: prompt, period: .current())
    }

    func getSnapshot(in context: Context, completion: @escaping (MirrorPromptEntry) -> Void) {
        let now = Date()
        let period = MirrorPeriod.current(for: now)
        let prompt = MirrorPromptStore.scheduledPrompt(for: now, period: period)
        completion(MirrorPromptEntry(date: now, prompt: prompt, period: period))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MirrorPromptEntry>) -> Void) {
        let now = Date()
        let period = MirrorPeriod.current(for: now)
        let prompt = MirrorPromptStore.scheduledPrompt(for: now, period: period)
        let entry = MirrorPromptEntry(date: now, prompt: prompt, period: period)
        let nextDate = MirrorPromptStore.nextTimelineDate(after: now)

        completion(Timeline(entries: [entry], policy: .after(nextDate)))
    }
}

struct MirrorHomeWidget: Widget {
    let kind = "MirrorHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MirrorHomeTimelineProvider()) { entry in
            MirrorHomeWidgetView(entry: entry)
                .widgetURL(MirrorDeepLink.promptURL(for: entry.prompt))
        }
        .configurationDisplayName("Mirror")
        .description("按一天的时间段展示 Mirror 的第一层提示。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct MirrorHomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MirrorPromptEntry

    var body: some View {
        ZStack {
            MirrorPaperBackground()
            promptTextLayout
        }
        .containerBackground(.clear, for: .widget)
    }

    private var promptTextLayout: some View {
        Text(entry.prompt.primaryText)
            .font(.system(size: promptFontSize, weight: .semibold))
            .foregroundStyle(.black.opacity(0.8))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.62)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(20)
            .offset(y: -12)
    }

    private var promptFontSize: CGFloat {
        switch family {
        case .systemSmall:
            return 32
        case .systemMedium:
            return 44
        default:
            return 54
        }
    }
}

private struct MirrorPaperBackground: View {
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.99, green: 0.99, blue: 0.98),
                            Color(red: 0.94, green: 0.95, blue: 0.95)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            ASCIITexture()
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))

            StaticWavyLines()
                .stroke(.black.opacity(0.08), lineWidth: 0.8)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
    }
}

private struct ASCIITexture: View {
    private let columns = Array(repeating: GridItem(.fixed(5), spacing: 1), count: 36)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(0..<900, id: \.self) { index in
                Text(index.isMultiple(of: 3) ? "0" : "1")
                    .font(.system(size: 5, weight: .regular, design: .monospaced))
                    .foregroundStyle(.black.opacity(index.isMultiple(of: 7) ? 0.06 : 0.035))
                    .frame(width: 5, height: 7)
            }
        }
        .rotationEffect(.degrees(1.4))
        .offset(x: -12, y: -12)
        .opacity(0.95)
    }
}

struct StaticWavyLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let gap: CGFloat = 11
        let total = Int(rect.width / gap) + 8

        for index in 0...total {
            let baseX = CGFloat(index) * gap - 24
            path.move(to: CGPoint(x: baseX, y: -10))

            var y: CGFloat = -10
            while y < rect.height + 20 {
                let x = baseX + sin((y + CGFloat(index) * 9) * 0.025) * 12
                path.addLine(to: CGPoint(x: x, y: y))
                y += 12
            }
        }

        return path
    }
}

private struct PageFold: View {
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            UnevenRoundedRectangle(
                topLeadingRadius: 54,
                bottomLeadingRadius: 8,
                bottomTrailingRadius: 28,
                topTrailingRadius: 4,
                style: .continuous
            )
            .fill(
                LinearGradient(
                    colors: [.white.opacity(0.96), Color(red: 0.82, green: 0.83, blue: 0.83).opacity(0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: .black.opacity(0.18), radius: 16, x: -6, y: 8)

            UnevenRoundedRectangle(
                topLeadingRadius: 54,
                bottomLeadingRadius: 8,
                bottomTrailingRadius: 28,
                topTrailingRadius: 4,
                style: .continuous
            )
            .stroke(.white.opacity(0.78), lineWidth: 1)
        }
    }
}

private struct WeatherMark: View {
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.34) {
            Text("24°")
                .font(.system(size: size, weight: .light))
                .foregroundStyle(.black.opacity(0.48))

            CloudRainIcon(size: size * 1.05)
        }
    }
}

struct CloudRainIcon: View {
    let size: CGFloat

    var body: some View {
        VStack(spacing: size * 0.06) {
            Image(systemName: "cloud")
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(.black.opacity(0.52))

            HStack(spacing: size * 0.16) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule()
                        .fill(Color(red: 0.34, green: 0.68, blue: 0.96))
                        .frame(width: size * 0.08, height: size * 0.28)
                        .rotationEffect(.degrees(24))
                }
            }
        }
    }
}

private struct PromptCTA: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .lineLimit(1)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.black.opacity(0.36))
    }
}
