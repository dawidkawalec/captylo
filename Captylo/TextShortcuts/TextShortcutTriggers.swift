import Foundation
import Observation

/// Keeps the keys of the text shortcuts that are on in step with the settings: a combo is a
/// `GlobalShortcut`, ⌘C ⌘C is watched by the event tap. Built idle; `AppState` applies the list
/// after `startServices`, so the design preview and the test host never take a combo.
@MainActor
@Observable
final class TextShortcutTriggers {
    /// Shortcuts whose combo could not be registered: another app holds it.
    private(set) var unavailable: Set<UUID> = []

    @ObservationIgnored private var combos: [UUID: GlobalShortcut] = [:]
    @ObservationIgnored private var doubleCopyID: UUID?
    @ObservationIgnored private let run: (UUID) -> Void
    @ObservationIgnored private let watchDoubleCopy: (Bool) -> Void

    /// - Parameters:
    ///   - watchDoubleCopy: turns the event tap's ⌘C ⌘C detection on or off.
    ///   - run: the keys of this shortcut were pressed.
    init(watchDoubleCopy: @escaping (Bool) -> Void, run: @escaping (UUID) -> Void) {
        self.watchDoubleCopy = watchDoubleCopy
        self.run = run
    }

    func apply(_ shortcuts: [TextShortcut]) {
        var wanted: [UUID: GlobalShortcut.Combo] = [:]
        doubleCopyID = nil
        for shortcut in shortcuts where shortcut.isEnabled {
            switch shortcut.trigger {
            case .combo(let hotkey): wanted[shortcut.id] = GlobalShortcut.Combo(hotkey)
            case .doubleCopy: doubleCopyID = doubleCopyID ?? shortcut.id
            case nil: break
            }
        }
        watchDoubleCopy(doubleCopyID != nil)

        // Free the old combos first: a combo may move from one shortcut to another.
        for (id, registered) in combos where wanted[id] != registered.combo {
            registered.unregister()
            combos[id] = nil
        }
        var failed: Set<UUID> = []
        for (id, combo) in wanted {
            let shortcut = combos[id] ?? GlobalShortcut(combo) { [weak self] in self?.run(id) }
            combos[id] = shortcut
            if !shortcut.register() {
                failed.insert(id)
            }
        }
        if unavailable != failed {
            unavailable = failed
        }
    }

    func doubleCopyPressed() {
        guard let doubleCopyID else { return }
        run(doubleCopyID)
    }
}
