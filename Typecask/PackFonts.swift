import SwiftUI

/// The fonts in a cask's On-Demand Resources tag, for drawing with in the app alone: Try It Out's, and those the
/// shortlist compares. FontInstaller registers them for every app instead.
enum PackFonts {
    /// The data of the cask's assets with these names, copied out of the tag's pack, which the data assets map: ending
    /// access unmaps it, and the fonts made from the mapping then read freed memory whenever anything draws them.
    /// Keeping the request while the editor was open wasn't enough: UIKit lays out a text view's selection after its
    /// sheet has gone, and build 17 crashed doing so in the background.
    static func data(_ names: [String], of cask: Cask,
                     progress: @escaping @MainActor (Double) -> Void = { _ in }) async throws -> [Data] {
        let request = try await access(cask.pack ?? cask.token, progress: progress)
        defer { request.endAccessingResources() }
        return names.compactMap { name in
            NSDataAsset(name: name)?.data.withUnsafeBytes { bytes in
                bytes.baseAddress.map { Data(bytes: $0, count: bytes.count) }
            }
        }
    }

    /// Downloads the tag, trying once more if iOS loses its own download: just after an update of the app, it can fail
    /// to move the pack into place, saying it doesn't exist, and the next try works.
    private static func access(_ tag: String, retries: Int = 1,
                               progress: @escaping @MainActor (Double) -> Void) async throws
        -> NSBundleResourceRequest {
        let request = NSBundleResourceRequest(tags: [tag])
        let observation = request.progress.observe(\.fractionCompleted) { @Sendable downloaded, _ in
            let fraction = downloaded.fractionCompleted
            Task { @MainActor in progress(fraction) }
        }
        defer { observation.invalidate() }
        do {
            try await request.beginAccessingResources()
            return request
        } catch CocoaError.fileNoSuchFile where retries > 0 {
            try await Task.sleep(for: .seconds(1))
            return try await access(tag, retries: retries - 1, progress: progress)
        }
    }
}
