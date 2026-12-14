import Foundation

/// Zips a folder with the system's built-in archiver: NSFileCoordinator `.forUploading` on a directory
/// hands back a temporary `.zip`. No third-party code. (KNOWN_RISKS: behaviour is documented but terse.)
enum Zipper {
    enum ZipError: LocalizedError {
        case failed
        var errorDescription: String? { String(localized: "Could not create the zip file. Free some space and try again.") }
    }

    nonisolated static func zip(folder: URL, to destination: URL) throws {
        var coordError: NSError?
        var inner: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: [.forUploading], error: &coordError) { tmp in
            do {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: tmp, to: destination)
            } catch { inner = error }
        }
        if let e = coordError ?? inner { throw e }
        guard FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) else { throw ZipError.failed }
    }
}
