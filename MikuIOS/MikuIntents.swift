import AppIntents
import Foundation

struct CallMikuIntent: AppIntent {
    static var title: LocalizedStringResource = "Позвать Мику"
    static var description = IntentDescription("Открывает Miku iOS и приветствует пользователя.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: "Мику уже здесь! ✨")
    }
}

struct MikuShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CallMikuIntent(),
            phrases: ["Позови Мику в \(.applicationName)", "Открой \(.applicationName)"],
            shortTitle: "Позвать Мику",
            systemImageName: "sparkles"
        )
    }
}
