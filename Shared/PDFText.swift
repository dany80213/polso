import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

/// Estrae il testo da un PDF, per i servizi che non leggono i PDF direttamente.
enum PDFText {
    /// Limite di caratteri inviati, per non far crescere troppo i costi.
    static let maxCharacters = 60_000

    static func block(for attachment: Attachment) -> String {
        let title = "[Documento PDF: \(attachment.displayName)]"
        #if canImport(PDFKit)
        guard let data = ImageStore.data(for: attachment.id), let document = PDFDocument(data: data) else {
            return title + "\n(file non disponibile su questo dispositivo)"
        }
        var text = document.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if text.isEmpty {
            return title + "\n(il PDF non contiene testo selezionabile, forse è una scansione)"
        }
        if text.count > maxCharacters {
            text = String(text.prefix(maxCharacters)) + "\n… (testo troncato)"
        }
        return title + "\n" + text
        #else
        return title
        #endif
    }
}
