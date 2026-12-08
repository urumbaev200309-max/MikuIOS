import SwiftUI
import UIKit

enum MikuPalette {
    static let bg0 = Color(red: 0.02, green: 0.09, blue: 0.11)
    static let bg1 = Color(red: 0.04, green: 0.20, blue: 0.23)
    static let teal = Color(red: 0.0, green: 0.90, blue: 0.80)
    static let pink = Color(red: 1.0, green: 0.44, blue: 0.65)
}

/// Настроение / анимация Мику. Теги [happy], [sad]… приходят из ответа нейросети.
enum MikuState: String, Codable, CaseIterable {
    case idle, talk, think, happy, love, dance, sleep, sad, wave, shy, surprised, angry, laugh, wink

    init(tag: String) {
        switch tag.lowercased() {
        case "happy", "joy", "cheer": self = .happy
        case "love": self = .love
        case "laugh": self = .laugh
        case "shy": self = .shy
        case "sad": self = .sad
        case "angry": self = .angry
        case "surprised": self = .surprised
        case "think": self = .think
        case "wink": self = .wink
        case "wave": self = .wave
        default: self = .idle
        }
    }

    struct Clip { let frames: [String]; let fps: Double; var bob: CGFloat = 0; var bobHz: Double = 0.5; var hop: CGFloat = 0; var sway: CGFloat = 0 }

    var clip: Clip {
        switch self {
        case .idle: return Clip(frames: ["idle", "idle2", "idle3", "idle4"], fps: 0.8, bob: 4, bobHz: 0.45)
        case .talk: return Clip(frames: ["talk1", "talk2", "talk3", "talk2"], fps: 9, bob: 2, bobHz: 3)
        case .think: return Clip(frames: ["think1", "think2", "think3"], fps: 2.2, bob: 2, bobHz: 0.5)
        case .happy: return Clip(frames: ["happy", "happy2"], fps: 3.5, bobHz: 1.6, hop: 12)
        case .love: return Clip(frames: ["love1", "love2"], fps: 3, bob: 4, bobHz: 1.5)
        case .dance: return Clip(frames: ["dance1", "dance2", "dance3", "dance4"], fps: 4.5, bobHz: 2.4, hop: 8, sway: 10)
        case .sleep: return Clip(frames: ["sleep", "sleep2", "sleep3"], fps: 0.9, bob: 2, bobHz: 0.3)
        case .sad: return Clip(frames: ["sad", "sad2"], fps: 1.4, bob: 1.5, bobHz: 0.4)
        case .wave: return Clip(frames: ["wave1", "wave2", "wave3", "wave2"], fps: 5, bob: 2, bobHz: 1)
        case .shy: return Clip(frames: ["shy"], fps: 1, bob: 2, bobHz: 1)
        case .surprised: return Clip(frames: ["surprised", "surprised2"], fps: 5, bobHz: 3, hop: 10)
        case .angry: return Clip(frames: ["angry"], fps: 1, bobHz: 6, sway: 3)
        case .laugh: return Clip(frames: ["laugh1", "laugh2"], fps: 5.5, bob: 5, bobHz: 5)
        case .wink: return Clip(frames: ["wink"], fps: 1, bob: 2, bobHz: 1)
        }
    }
}

enum SpriteStore {
    private static var cache: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage? {
        let key = "miku_" + name
        if let c = cache[key] { return c }
        guard let path = Bundle.main.path(forResource: key, ofType: "png"), let img = UIImage(contentsOfFile: path) else { return nil }
        cache[key] = img
        return img
    }
}

struct SpriteImage: View {
    let name: String
    var body: some View {
        if let ui = SpriteStore.image(name) {
            Image(uiImage: ui).resizable().interpolation(.none).scaledToFit()
        } else {
            Image(systemName: "sparkles").resizable().scaledToFit().foregroundStyle(MikuPalette.teal)
        }
    }
}

/// Анимированная пиксельная Мику: кадры + процедурное движение (подпрыгивание, покачивание, моргание).
struct MikuSprite: View {
    var state: MikuState
    var size: CGFloat = 160

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let c = state.clip
            let blink = state == .idle && t.truncatingRemainder(dividingBy: 4.6) < 0.14
            let name = blink ? "blink" : c.frames[Int(t * c.fps) % c.frames.count]
            let dy = -c.bob * CGFloat(sin(2 * .pi * c.bobHz * t)) - c.hop * CGFloat(abs(sin(.pi * c.bobHz * t)))
            let dx = c.sway * CGFloat(sin(2 * .pi * 1.3 * t))
            SpriteImage(name: name)
                .frame(width: size, height: size)
                .offset(x: dx, y: dy)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
        }
    }
}
