import Combine
import Foundation
import LupkaCore

enum PopupState: Equatable {
    case loading
    case authorizationRequired
    case screenRecordingRequired
    case translated
    case saved
    case alreadySaved
    case error(String)
}

enum PopupSaveOutcome: Equatable {
    case saved
    case alreadySaved
}

enum PopupInteractionError: LocalizedError {
    case backlogUnavailable

    var errorDescription: String? {
        L10n.text("Backlog saving is not configured yet.")
    }
}

@MainActor
final class PopupModel: ObservableObject {
    typealias SaveHandler = (WordSelection, Translation) async throws -> PopupSaveOutcome
    typealias AuthorizationHandler = () async throws -> Translation

    @Published private(set) var state: PopupState = .loading
    @Published private(set) var translation: Translation?
    @Published private(set) var isSaving = false

    let selection: WordSelection?

    private let saveHandler: SaveHandler?
    private let containsLemma: (String) -> Bool
    private let errorDismissalDelay: TimeInterval
    private let onDismiss: (PopupModel) -> Void
    private var authorizationHandler: AuthorizationHandler?
    private var screenRecordingSetup: (() -> Void)?
    private var errorDismissalTask: Task<Void, Never>?
    private var displayedError: Error?
    private var isInvalidated = false

    init(
        selection: WordSelection? = nil,
        saveHandler: SaveHandler? = nil,
        containsLemma: @escaping (String) -> Bool = { _ in false },
        errorDismissalDelay: TimeInterval = 2.5,
        onDismiss: @escaping (PopupModel) -> Void = { _ in }
    ) {
        self.selection = selection
        self.saveHandler = saveHandler
        self.containsLemma = containsLemma
        self.errorDismissalDelay = errorDismissalDelay
        self.onDismiss = onDismiss
    }

    func showTranslation(_ translation: Translation) {
        guard !isInvalidated, state == .loading, selection != nil else {
            return
        }
        self.translation = translation
        state = containsLemma(translation.lemma) ? .alreadySaved : .translated
    }

    func showAuthorizationRequired(using authorizationHandler: @escaping AuthorizationHandler) {
        guard !isInvalidated else {
            return
        }
        invalidateErrorDismissal()
        self.authorizationHandler = authorizationHandler
        state = .authorizationRequired
    }

    func authorizeTranslation() async {
        guard !isInvalidated, state == .authorizationRequired, let authorizationHandler else {
            return
        }
        state = .loading
        do {
            showTranslation(try await authorizationHandler())
        } catch KeychainAPIKeyError.authorizationRequired {
            showAuthorizationRequired(using: authorizationHandler)
        } catch {
            showError(error)
        }
    }

    func save() async {
        guard !isInvalidated, state == .translated, !isSaving,
              let selection, let translation else {
            return
        }
        guard let saveHandler else {
            showError(PopupInteractionError.backlogUnavailable)
            return
        }

        isSaving = true
        defer { isSaving = false }
        do {
            switch try await saveHandler(selection, translation) {
            case .saved:
                state = .saved
            case .alreadySaved:
                state = .alreadySaved
            }
        } catch {
            showError(error)
        }
    }

    func showError(_ error: Error) {
        guard !isInvalidated else { return }
        showError(message: L10n.message(for: error))
        displayedError = error
    }

    func refreshLanguage() {
        if case .error = state, let displayedError {
            state = .error(L10n.message(for: displayedError))
        } else {
            objectWillChange.send()
        }
    }

    func showScreenRecordingRequired(using setup: @escaping () -> Void) {
        guard !isInvalidated else { return }
        invalidateErrorDismissal()
        screenRecordingSetup = setup
        state = .screenRecordingRequired
    }

    func openScreenRecordingSettings() {
        guard !isInvalidated, state == .screenRecordingRequired, let screenRecordingSetup else { return }
        dismiss()
        screenRecordingSetup()
    }

    func showError(message: String) {
        guard !isInvalidated else {
            return
        }
        invalidateErrorDismissal()
        state = .error(message)
        errorDismissalTask = Task { [weak self, errorDismissalDelay] in
            do {
                try await Task.sleep(nanoseconds: UInt64(errorDismissalDelay * 1_000_000_000))
            } catch {
                return
            }
            guard !Task.isCancelled else {
                return
            }
            self?.dismiss()
        }
    }

    func dismiss() {
        guard !isInvalidated else {
            return
        }
        invalidate()
        onDismiss(self)
    }

    func invalidate() {
        isInvalidated = true
        screenRecordingSetup = nil
        invalidateErrorDismissal()
    }

    private func invalidateErrorDismissal() {
        errorDismissalTask?.cancel()
        errorDismissalTask = nil
        displayedError = nil
    }
}
