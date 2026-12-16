import Foundation

struct Credentials {
    let manifest: String
    let valid: Bool
    let trusted: Bool
    let ai: Bool

    static func read(_ data: Data, mime: String) -> Credentials? {
        data.withUnsafeBytes { bytes in
            guard let p = read_report(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, mime) else {
                return nil
            }
            defer { _ = c2pa_free(p) }
            typealias Dict = [String: Any]
            guard
                let report = try? JSONSerialization.jsonObject(with: Data(bytes: p, count: strlen(p))) as? Dict,
                let id = report["active_manifest"] as? String,
                let manifests = report["manifests"] as? [String: Dict],
                manifests[id] != nil,
                let results = report["validation_results"] as? Dict,
                let active = results["activeManifest"] as? Dict
            else { return nil }
            let state = report["validation_state"] as? String
            let checks = (active["success"] as? [Dict] ?? []).compactMap { $0["code"] as? String }
            let valid =
                (state == "Valid" || state == "Trusted") && checks.contains("claimSignature.validated")
                && (checks.contains("assertion.dataHash.match") || checks.contains("assertion.boxesHash.match"))
            let assertions = manifests.values.compactMap { $0["assertions"] }
            let info = (try? JSONSerialization.data(withJSONObject: assertions)) ?? Data()
            return Credentials(
                manifest: id, valid: valid, trusted: state == "Trusted",
                ai: Markers.contains(String(decoding: info, as: UTF8.self)))
        }
    }
}
