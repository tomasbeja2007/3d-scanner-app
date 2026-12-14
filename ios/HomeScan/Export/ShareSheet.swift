import SwiftUI
import UIKit

/// System share sheet (AirDrop, WhatsApp, Mail, Files…). Files only; no links to any server.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.excludedActivityTypes = [.assignToContact, .addToReadingList, .postToFacebook, .postToWeibo, .postToVimeo, .postToFlickr, .postToTencentWeibo]
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// "Save to Files": a copy of the exported files in a folder the user picks.
struct SaveToFilesPicker: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: urls, asCopy: true)
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
}
