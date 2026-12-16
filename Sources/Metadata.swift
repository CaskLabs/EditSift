import Foundation
import zlib

struct Problem: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

enum Markers {
    static func contains(_ s: String) -> Bool {
        let v = s.lowercased()
        return [
            "firefly", "generative expand", "generative fill", "generative remove",
            "genaiinfo", "genaiid", "trainedalgorithmicmedia", "generativeexpand",
            "generativefill", "generativeremove",
        ].contains { v.contains($0) }
    }
}

enum XMP {
    static let crs = "http://ns.adobe.com/camera-raw-settings/1.0/"
    static let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    static func clean(_ data: Data) throws -> Data {
        guard let xml = String(data: data, encoding: .utf8), !xml.contains("<!DOCTYPE"),
            !xml.contains("<!ENTITY"), !xml.contains("\0"), data.count < 4_000_000
        else {
            throw Problem(String(localized: "This XMP format is not supported."))
        }
        guard !xml.contains("HasExtendedXMP"), !xml.contains("dcterms:provenance"),
            !xml.lowercased().contains("c2pa:")
        else {
            throw Problem(String(localized: "The XMP contains an external reference. The file is unchanged."))
        }
        let doc = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever, .nodePreserveAll])
        guard let root = doc.rootElement() else { throw Problem(String(localized: "The XMP could not be read.")) }
        var edited = false
        // Find the complete Camera Raw filter, including its generated variants.
        // Leave titles, descriptions, attribution and unrelated filters alone.
        func walk(_ e: XMLElement, depth: Int) throws {
            guard depth < 96 else { throw Problem(String(localized: "The XMP is nested too deeply.")) }
            let keys = [
                "genaiinfo", "genaiid", "generativeexpand", "generativefill", "generativeremove",
                "fireflyversion",
            ]
            func target(_ n: XMLNode) -> Bool {
                let key = n.localName?.lowercased() ?? ""
                return (n.uri == crs && keys.contains(key))
                    || (key == "digitalsourcetype" && (n.uri ?? "").contains("iptc.org")
                        && Markers.contains(n.stringValue ?? ""))
            }
            for a in e.attributes ?? [] where target(a) {
                a.detach()
                edited = true
            }
            for case let child as XMLElement in e.children ?? [] {
                let filter =
                    child.localName == "li" && child.uri == rdf && e.localName == "Seq" && e.uri == rdf
                    && e.parent?.localName == "Filters" && e.parent?.uri == crs
                if target(child) || (filter && Markers.contains(child.xmlString)) {
                    child.detach()
                    edited = true
                } else {
                    try walk(child, depth: depth + 1)
                }
            }
        }
        try walk(root, depth: 0)
        if !edited { return data }
        var serialized = doc.xmlString(options: [.nodePreserveAll])
        // Foundation adds an XML declaration to packets which started with xpacket.
        if !xml.hasPrefix("<?xml "), serialized.hasPrefix("<?xml "), let end = serialized.range(of: "?>") {
            serialized.removeSubrange(..<end.upperBound)
        }
        var out = Data(serialized.utf8)
        // Keep offsets stable for credentials that explicitly exclude this packet.
        if out.count < data.count { out.append(Data(repeating: 32, count: data.count - out.count)) }
        guard (try? XMLDocument(data: out, options: .nodeLoadExternalEntitiesNever)) != nil else {
            throw Problem(String(localized: "The edited XMP could not be verified."))
        }
        return out
    }
}

private func be<T: FixedWidthInteger>(_ x: T) -> Data {
    var v = x.bigEndian
    return withUnsafeBytes(of: &v) { Data($0) }
}
private func checksum(_ bytes: Data) -> UInt32 {
    bytes.withUnsafeBytes {
        UInt32(truncatingIfNeeded: crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count)))
    }
}

struct Container {
    let source: Data
    let mime: String
    private var replacements: [(Range<Int>, Data)] = []
    private var manifests: [Range<Int>] = []
    var hasC2PA: Bool { !manifests.isEmpty }
    var hasEdits: Bool { !replacements.isEmpty }
    static let malformed = Problem(String(localized: "The image structure is damaged or unsupported."))
    static let png = Data([137, 80, 78, 71, 13, 10, 26, 10])
    init(_ data: Data) throws {
        source = data
        if data.starts(with: [255, 216]) {
            mime = "image/jpeg"
            try jpeg()
        } else if data.starts(with: Self.png) {
            mime = "image/png"
            try pngChunks()
        } else {
            throw Problem(String(localized: "Choose a JPEG or PNG image."))
        }
    }

    private mutating func jpeg() throws {
        let b = source
        let header = Data("http://ns.adobe.com/xap/1.0/\0".utf8)
        var i = 2
        var ids = Set<UInt16>()
        var boxes: [(UInt16, Range<Int>)] = []
        let uuid = Data([99, 50, 112, 97, 0, 17, 0, 16, 128, 0, 0, 170, 0, 56, 155, 113])
        var scan = false
        while i + 4 <= b.count {
            guard b[i] == 255 else { throw Self.malformed }
            if b[i + 1] == 255 {
                i += 1
                continue
            }
            let tag = b[i + 1]
            let n = Int(b[i + 2]) * 256 + Int(b[i + 3])
            let end = i + 2 + n
            guard n >= 2, end <= b.count else { throw Self.malformed }
            if tag == 218 {
                scan = true
                break
            }
            let payload = b[i + 4..<end]
            if tag == 235 && payload.starts(with: [74, 80]) {
                guard payload.count >= 8 else { throw Self.malformed }
                let id = (UInt16(b[i + 6]) << 8) | UInt16(b[i + 7])
                boxes.append((id, i..<end))
                if payload.prefix(96).range(of: uuid) != nil { ids.insert(id) }
            } else if tag == 225 && payload.starts(with: header) {
                let packet = Data(payload.dropFirst(header.count))
                let cleaned = try XMP.clean(packet)
                if cleaned != packet {
                    guard header.count + cleaned.count + 2 <= 65535 else { throw Self.malformed }
                    let segment =
                        Data([255, 225]) + be(UInt16(header.count + cleaned.count + 2)) + header + cleaned
                    replacements.append((i..<end, segment))
                }
            } else if tag == 225 && payload.starts(with: "http://ns.adobe.com/xmp/extension/".utf8) {
                throw Problem(String(localized: "Extended XMP is not supported."))
            }
            i = end
        }
        guard scan, b.suffix(2) == Data([255, 217]) else { throw Self.malformed }
        manifests = boxes.filter { ids.contains($0.0) }.map { $0.1 }
        if !boxes.isEmpty && manifests.isEmpty {
            throw Problem(String(localized: "Unknown JUMBF block. The file is unchanged."))
        }
    }

    private mutating func pngChunks() throws {
        let b = source
        let key = Data("XML:com.adobe.xmp\0".utf8)
        var i = 8
        while i + 12 <= b.count {
            let n = b[i..<i + 4].reduce(0) { $0 * 256 + Int($1) }
            let end = i + n + 12
            guard end <= b.count else { throw Self.malformed }
            let tag = String(decoding: b[i + 4..<i + 8], as: UTF8.self)
            let payload = b[i + 8..<end - 4]
            guard be(checksum(b[i + 4..<end - 4])) == b[end - 4..<end] else { throw Self.malformed }
            if tag == "caBX" { manifests.append(i..<end) }
            if ["iTXt", "tEXt", "zTXt"].contains(tag) && payload.starts(with: key) {
                var prefix = key
                if tag == "iTXt" { prefix.append(contentsOf: [0, 0, 0, 0]) }
                guard tag != "zTXt", payload.starts(with: prefix) else {
                    throw Problem(String(localized: "Compressed or localized XMP is not supported."))
                }
                let packet = Data(payload.dropFirst(prefix.count))
                let cleaned = try XMP.clean(packet)
                if cleaned != packet {
                    let body = Data(tag.utf8) + prefix + cleaned
                    replacements.append((i..<end, be(UInt32(body.count - 4)) + body + be(checksum(body))))
                }
            }
            i = end
            if tag == "IEND", i == b.count { return }
        }
        throw Self.malformed
    }

    func render(strip: Bool) -> Data {
        var edits = replacements
        if strip { edits += manifests.map { ($0, Data()) } }
        var result = Data()
        var cursor = 0
        for (range, value) in edits.sorted(by: { $0.0.lowerBound < $1.0.lowerBound }) {
            result.append(source[cursor..<range.lowerBound])
            result.append(value)
            cursor = range.upperBound
        }
        result.append(source[cursor...])
        return result
    }
}
