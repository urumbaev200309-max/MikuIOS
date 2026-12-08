import WidgetKit
import SwiftUI
import ActivityKit

struct MikuEntry: TimelineEntry {
    let date: Date
    let phrase: String
    let sprite: String
}

struct MikuProvider: TimelineProvider {
    private static let phrases = [
        ("Твоя карманная Мику", "idle"), ("Не забудь про лук-порей!", "happy"),
        ("Как настроение?", "wave"), ("Включи музыку, потанцуем?", "dance"), ("Я скучала!", "love")
    ]
    func placeholder(in context: Context) -> MikuEntry { MikuEntry(date: Date(), phrase: "Мику на связи", sprite: "idle") }
    func getSnapshot(in context: Context, completion: @escaping (MikuEntry) -> ()) {
        completion(MikuEntry(date: Date(), phrase: "Твоя карманная Мику", sprite: "happy"))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<MikuEntry>) -> ()) {
        let entries = Self.phrases.enumerated().map { i, p in
            MikuEntry(date: Date().addingTimeInterval(Double(i) * 1800), phrase: p.0, sprite: p.1)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct MikuWidgetEntryView: View {
    var entry: MikuProvider.Entry
    var body: some View {
        VStack(spacing: 4) {
            SpriteImage(name: entry.sprite).frame(maxHeight: 80)
            Text(entry.phrase)
                .font(.system(.caption, design: .rounded).weight(.bold))
                .foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [MikuPalette.bg0, MikuPalette.bg1], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

@main
struct MikuWidgetBundle: WidgetBundle {
    var body: some Widget {
        MikuHomeWidget()
        MikuLiveActivityWidget()
    }
}

struct MikuHomeWidget: Widget {
    let kind: String = "MikuHomeWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MikuProvider()) { entry in
            MikuWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Miku")
        .description("Карманная Мику на экране «Домой».")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct MikuLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MikuLiveAttributes.self) { context in
            HStack(spacing: 12) {
                SpriteImage(name: "happy").frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.status).font(.headline)
                    Label(context.state.trackTitle, systemImage: "music.note").font(.caption).lineLimit(1).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                Label("\(context.state.mood)%", systemImage: "heart.fill").foregroundStyle(MikuPalette.pink).font(.subheadline.weight(.bold))
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.04, green: 0.18, blue: 0.2))
            .foregroundStyle(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { SpriteImage(name: "happy").frame(width: 40, height: 40) }
                DynamicIslandExpandedRegion(.trailing) {
                    Label("\(context.state.mood)%", systemImage: "heart.fill").foregroundStyle(MikuPalette.pink)
                }
                DynamicIslandExpandedRegion(.center) { Text(context.state.status).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { Label(context.state.trackTitle, systemImage: "music.note").lineLimit(1) }
            } compactLeading: {
                SpriteImage(name: "idle").frame(width: 22, height: 22)
            } compactTrailing: {
                Image(systemName: "music.note").foregroundStyle(MikuPalette.teal)
            } minimal: {
                SpriteImage(name: "idle").frame(width: 20, height: 20)
            }
        }
    }
}
