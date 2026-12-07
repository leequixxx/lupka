import SwiftUI

struct PopupView: View {
    @ObservedObject var model: PopupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                heading
                Spacer()
                Button(action: model.dismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(L10n.text("Close"))
            }

            if let translation = model.translation {
                if !translation.partOfSpeech.isEmpty {
                    Text(translation.partOfSpeech)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Text(translation.translation)
                    .font(.title3)
                if !translation.note.isEmpty {
                    Text(translation.note)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            status

            if let sourceLine = model.selection?.sourceLine {
                Text(sourceLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var heading: some View {
        if let selection = model.selection {
            if let translation = model.translation {
                Text("\(selection.target.text) → \(translation.lemma)")
                    .font(.headline)
            } else {
                Text(selection.target.text)
                    .font(.headline)
            }
        } else {
            Text("Lupka")
                .font(.headline)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch model.state {
        case .loading:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(L10n.text("Translating…"))
                    .foregroundStyle(.secondary)
            }
        case .authorizationRequired:
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("Lupka needs your permission to read the provider key from Keychain."))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L10n.text("Authorize Translation")) {
                    Task {
                        await model.authorizeTranslation()
                    }
                }
            }
        case .screenRecordingRequired:
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("Allow Lupka to record the screen to look up words."))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L10n.text("Open System Settings"), action: model.openScreenRecordingSettings)
            }
        case .translated:
            HStack {
                Button(L10n.text("＋ Add to backlog")) {
                    Task {
                        await model.save()
                    }
                }
                .disabled(model.isSaving)
                if model.isSaving {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        case .saved:
            Label(L10n.text("Saved"), systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .alreadySaved:
            Label(L10n.text("In backlog"), systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .error(let message):
            Text(message)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
