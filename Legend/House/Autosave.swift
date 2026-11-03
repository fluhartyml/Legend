//
//  Autosave.swift
//  Legend
//
//  Every editor saves on its own a moment after the last change, and shaking the iPhone undoes it (Edit → Undo, ⌘Z on
//  the Mac). REM: his words, 2026-11-02: "Does save button work it should save each character typed automatically" →
//  "yes make them all autosave shake to undo".

import SwiftUI

/// Keeps the undo steps' target alive (UndoManager wants an object).
@MainActor private final class UndoTarget { static let shared = UndoTarget() }

private struct Autosave<V: Equatable>: ViewModifier {
    @Binding var value: V
    let dirty: Bool
    let ready: Bool
    let save: () async -> Void
    @Environment(\.undoManager) private var undoManager
    @State private var lastSaved: V?

    func body(content: Content) -> some View {
        content
            .onAppear { if lastSaved == nil { lastSaved = value } }
            .task(id: value) {
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled else { return }
                // REM: code check 2026-11-02 (#36 FAIL): the first value seen can be the blank draft before the editor
                // loads its data, and undoing to it would wipe rules or levels. Whenever nothing is unsaved, the current
                // value IS what's stored, so it becomes the undo baseline.
                guard dirty else { lastSaved = value; return }
                guard ready else { return }
                let before = lastSaved
                await save()
                lastSaved = value
                // Shake to undo: puts back what was saved before this change (which then saves itself again).
                if let before, before != value {
                    let binding = $value
                    undoManager?.registerUndo(withTarget: UndoTarget.shared) { _ in
                        Task { @MainActor in binding.wrappedValue = before }
                    }
                    undoManager?.setActionName("Changes")
                }
            }
    }
}

extension View {
    /// Saves `value` 0.8 s after it last changed, when `dirty` (differs from what's stored) and `ready` (every rule reads).
    func autosave<V: Equatable>(_ value: Binding<V>, dirty: Bool, ready: Bool = true, save: @escaping () async -> Void) -> some View {
        modifier(Autosave(value: value, dirty: dirty, ready: ready, save: save))
    }
}

/// The line that replaces a Save button.
struct AutosaveStatus: View {
    let working: Bool
    let dirty: Bool
    var ready = true
    var notReady = "Not saved: fix what's marked in red."

    #if os(iOS)
    static let undoHint = " Shake to undo."
    #elseif os(macOS)
    static let undoHint = " ⌘Z to undo."
    #else
    static let undoHint = ""
    #endif

    var body: some View {
        HStack {
            Text(working ? "Saving…" : !ready ? notReady : dirty ? "Saving soon…" : "All changes saved." + Self.undoHint)
                .font(AppFont.body).foregroundStyle(ready ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if working { ProgressView() }
        }
    }
}
