import AppKit
import zlib

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }
func expect(_ condition: Bool, _ reason: String) {
    if !condition {
        print("FAIL:", reason)
        exit(1)
    }
}
func big<T: FixedWidthInteger>(_ x: T) -> Data {
    var v = x.bigEndian
    return withUnsafeBytes(of: &v) { Data($0) }
}

let app = Bundle(url: Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("EditSift.app"))!
expect(app.developmentLocalization == "en", "English fallback")
expect(app.localizations.contains("en") && app.localizations.contains("de"), "bundled languages")
let german = Bundle(url: app.resourceURL!.appendingPathComponent("de.lproj"))!
expect(String(localized: "Saving \(2) of \(4)", bundle: german) == "Speichere 2 von 4", "German progress")
expect(String(localized: "Saved \("🌄.jpg")", bundle: german) == "🌄.jpg gespeichert", "German filename")
print("OK English fallback and German translations")

let xmp = Data(
    """
    <x:xmpmeta xmlns:x="adobe:ns:meta/">
    <rdf:RDF xmlns:rdf="\(XMP.rdf)">
    <rdf:Description xmlns:crs="\(XMP.crs)" xmlns:dc="http://purl.org/dc/elements/1.1/" dc:title="Firefly Night">
    <crs:FilterList><rdf:Description><crs:Filters><rdf:Seq>
    <rdf:li><rdf:Description crs:Name="Flattened"/></rdf:li>
    <rdf:li><rdf:Description crs:Name="Expand" crs:Title="Generative Expand"><crs:GenAIInfo>com.adobe.firefly.version</crs:GenAIInfo></rdf:Description></rdf:li>
    </rdf:Seq></crs:Filters></rdf:Description></crs:FilterList>
    </rdf:Description></rdf:RDF></x:xmpmeta>
    """.utf8)
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false,
    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
for ext in ["jpg", "png"] {
    let source = bitmap.representation(using: ext == "jpg" ? .jpeg : .png, properties: [:])!
    var input = source
    if ext == "jpg" {
        let payload = Data("http://ns.adobe.com/xap/1.0/\0".utf8) + xmp
        input.insert(contentsOf: Data([255, 225]) + big(UInt16(payload.count + 2)) + payload, at: 2)
    } else {
        let body = Data("iTXtXML:com.adobe.xmp\0\0\0\0\0".utf8) + xmp
        let crc = body.withUnsafeBytes {
            UInt32(truncatingIfNeeded: crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt(body.count)))
        }
        input.insert(contentsOf: big(UInt32(body.count - 4)) + body + big(crc), at: 33)
    }
    let file = folder.appendingPathComponent("Photo.\(ext)")
    try input.write(to: file)
    let finding = Engine.inspect(file)
    expect(finding.available(strip: false), finding.note(strip: false))
    let url = try Engine.save(file, folder: folder, strip: false)
    let other = try Engine.save(file, folder: folder, strip: false)
    expect(url.lastPathComponent == "Photo-cleaned.\(ext)", "English filename")
    expect(other.lastPathComponent == "Photo-cleaned-2.\(ext)", "numbered filename")
    let data = try Data(contentsOf: url)
    expect(try Data(contentsOf: file) == input, "source changed")
    expect(!Engine.inspect(url).available(strip: false), "idempotence")
    expect(
        data.range(of: Data("GenAIInfo".utf8)) == nil && data.range(of: Data("Generative Expand".utf8)) == nil,
        "AI filter")
    expect(
        data.range(of: Data("Firefly Night".utf8)) != nil && data.range(of: Data("Flattened".utf8)) != nil,
        "unrelated metadata")
    expect(
        data.suffix(source.count - (ext == "jpg" ? 2 : 33)) == source.dropFirst(ext == "jpg" ? 2 : 33),
        "encoded pixels changed")
    print("OK", ext, "cleanup, metadata, idempotence, no overwrite")
}
for input in [Data(), Data([255, 216, 255, 225, 0, 1]), Container.png + Data(repeating: 0, count: 12)] {
    expect((try? Container(input)) == nil, "invalid container")
}
expect((try? XMP.clean(Data("<!DOCTYPE x><x/>".utf8))) == nil, "DTD")
print("OK malformed inputs")
if CommandLine.arguments.count > 1 {
    let url = URL(fileURLWithPath: CommandLine.arguments[1])
    let original = try Data(contentsOf: url)
    let (result, protected) = try Engine.process(url, strip: false)
    expect(
        result.verified && result.xmp && result.signedAI && !result.preserves && protected == nil,
        "protected mode")
    let signed = try Container(original)
    let candidate = signed.render(strip: false)
    let verification = Credentials.read(candidate, mime: signed.mime)
    expect(verification != nil && verification?.valid == false, "SDK failed to detect a changed binding")
    expect(try Container(candidate).hasC2PA, "candidate must keep the original manifest")
    let exported = try Engine.save(url, folder: folder, strip: true)
    let cleaned = try Data(contentsOf: exported)
    expect(try Data(contentsOf: url) == original, "signed original changed")
    let c = try Container(cleaned)
    expect(!c.hasC2PA && !c.hasEdits && Credentials.read(cleaned, mime: c.mime) == nil, "postflight")
    let sos = Data([255, 218])
    let a = original.range(of: sos, options: .backwards)!.lowerBound
    let b = cleaned.range(of: sos, options: .backwards)!.lowerBound
    expect(original[a...] == cleaned[b...], "JPEG scan differs")
    expect(!Markers.contains(String(decoding: cleaned.prefix(b), as: UTF8.self)), "marker remains")
    expect(Engine.inspect(exported).thumbnail != nil, "decode")
    print("OK signed Lightroom JPEG, rejected hash mismatch, explicit unsigned copy, unchanged scan")
}
