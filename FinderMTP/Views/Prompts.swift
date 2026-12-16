import SwiftUI

/// Foglio generico con un campo di testo (nuova cartella, rinomina, vai alla cartella).
struct TextPromptView: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey?
    let confirmTitle: LocalizedStringKey
    let onConfirm: (String) -> Void

    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(title: LocalizedStringKey, message: LocalizedStringKey?, initialText: String, confirmTitle: LocalizedStringKey,
         onConfirm: @escaping (String) -> Void) {
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        _text = State(initialValue: initialText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            TextField("", text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit(confirm)
            HStack {
                Spacer()
                Button("Annulla", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func confirm() {
        let value = text.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return }
        dismiss()
        onConfirm(value)
    }
}

