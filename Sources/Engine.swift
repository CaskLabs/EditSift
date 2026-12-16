import Foundation
import ImageIO

struct Finding: Identifiable {
    var id: URL { url }
    let url: URL
    var thumbnail: CGImage?
    var signed = false, verified = false, trusted = false, signedAI = false, xmp = false
    var preserves = false
    var failure: String?
    var saved: URL?
    var saveError: String?

    func available(strip: Bool) -> Bool {
        failure == nil && (strip ? (xmp || signedAI) : (xmp && preserves && !signedAI))
    }
    func note(strip: Bool) -> String {
        if let failure { return failure }
        if let saveError { return saveError }
        if let saved { return String(localized: "Saved \(saved.lastPathComponent)") }
        if strip && available(strip: true) && signed {
            return xmp
                ? String(localized: "Removes all Content Credentials and detected AI fields in XMP.")
                : String(localized: "The AI edit is signed. Exporting removes all Content Credentials.")
        }
        if signedAI { return String(localized: "Skipped because the signed history includes AI edits.") }
        if !xmp { return String(localized: "No supported AI metadata found.") }
        if signed && !verified { return String(localized: "Skipped because the Content Credentials are invalid or could not be verified.") }
        if signed && !preserves { return String(localized: "Skipped because the signature also covers the XMP.") }
        return signed
            ? String(localized: "XMP can be cleaned without invalidating the signature.")
            : String(localized: "AI fields can be removed from XMP.")
    }
}

enum Engine {
    static func process(_ url: URL, strip: Bool? = nil) throws -> (Finding, Data?) {
        let attr = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard attr.isRegularFile == true, let size = attr.fileSize, size <= 180_000_000 else {
            throw Problem(String(localized: "Choose an image file no larger than 180 MB."))
        }
        let source = try Data(contentsOf: url)
        let file = try Container(source)
        guard let image = CGImageSourceCreateWithData(source as CFData, nil),
            CGImageSourceGetStatus(image) == .statusComplete
        else { throw Container.malformed }
        var result = Finding(url: url)
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 140,
        ]
        result.thumbnail = CGImageSourceCreateThumbnailAtIndex(image, 0, opts as CFDictionary)
        result.xmp = file.hasEdits
        result.signed = file.hasC2PA
        result.preserves = !file.hasC2PA
        if file.hasC2PA, let before = Credentials.read(source, mime: file.mime) {
            result.signedAI = before.ai
            result.verified = before.valid
            result.trusted = before.trusted
            if file.hasEdits && before.valid {
                let candidate = file.render(strip: false)
                if let after = Credentials.read(candidate, mime: file.mime) {
                    result.preserves =
                        after.valid && after.manifest == before.manifest && after.trusted == before.trusted
                        && after.ai == before.ai
                }
            }
        }
        guard let strip, result.available(strip: strip) else { return (result, nil) }
        let out = file.render(strip: strip)
        let check = try Container(out)
        guard !check.hasEdits, check.hasC2PA == (!strip && file.hasC2PA),
            out != source
        else { throw Problem(String(localized: "Verification failed. No file was written.")) }
        if !check.hasC2PA, Credentials.read(out, mime: file.mime) != nil {
            throw Problem(String(localized: "Additional Content Credentials found. No file was written."))
        }
        return (result, out)
    }

    static func inspect(_ url: URL) -> Finding {
        do { return try process(url).0 } catch { return Finding(url: url, failure: error.localizedDescription) }
    }
    static func save(_ url: URL, folder: URL, strip: Bool) throws -> URL {
        let (result, output) = try process(url, strip: strip)
        guard let output else { throw Problem(result.note(strip: strip)) }
        let stem = url.deletingPathExtension().lastPathComponent
        let suffix = strip && result.signed ? String(localized: "without-C2PA") : String(localized: "cleaned")
        // Publish the fully written copy in one step and never replace an existing name.
        let temp = folder.appendingPathComponent(".bildspur-" + UUID().uuidString)
        try output.write(to: temp, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: temp) }
        for i in 1...9999 {
            let name = stem + "-" + suffix + (i == 1 ? "" : "-\(i)")
            let dst = folder.appendingPathComponent(name).appendingPathExtension(url.pathExtension)
            if renamex_np(temp.path, dst.path, UInt32(RENAME_EXCL)) == 0 { return dst }
            if errno != EEXIST { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        throw Problem(String(localized: "No unused filename is available."))
    }
}
