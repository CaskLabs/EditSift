import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let ink = Color(red: 0.105, green: 0.195, blue: 0.19)
private let teal = Color(red: 0.035, green: 0.40, blue: 0.34)
private let sand = Color(red: 0.969, green: 0.971, blue: 0.955)
private let muted = Color(red: 0.31, green: 0.38, blue: 0.375)
private let amber = Color(red: 0.62, green: 0.30, blue: 0.055)

@MainActor final class Model: ObservableObject {
    static let shared = Model()
    @Published var files: [Finding] = []
    @Published var strip = false
    @Published var busy = false
    @Published var status = ""
    var ready: [Finding] { files.filter { $0.available(strip: strip) && $0.saved == nil } }
    var saved: [URL] { files.compactMap(\.saved) }
    private var queue: [URL] = []

    func open() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.jpeg, .png]
        p.allowsMultipleSelection = true
        p.prompt = "Hinzufügen"
        if p.runModal() == .OK { add(p.urls) }
    }
    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL {
            let u = url.standardizedFileURL
            if !queue.contains(u) && !files.contains(where: { $0.url == u }) { queue.append(u) }
        }
        drain()
    }
    private func drain() {
        guard !busy, !queue.isEmpty else { return }
        busy = true
        Task {
            while let url = queue.first {
                status = "Prüfe " + url.lastPathComponent
                let item = await Task.detached(priority: .userInitiated) { Engine.inspect(url) }.value
                files.append(item)
                queue.removeFirst()
            }
            status = ""
            busy = false
        }
    }
    func export() {
        let jobs = ready.map(\.url)
        let remove = strip
        guard !jobs.isEmpty, !busy else { return }
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.directoryURL = jobs.first?.deletingLastPathComponent()
        p.prompt = "Hier speichern"
        p.message =
            remove
            ? "Die Kopien enthalten keine eingebetteten Content Credentials."
            : "Wähle einen Ordner für die geprüften Kopien."
        guard p.runModal() == .OK, let folder = p.url else { return }
        busy = true
        Task {
            for (i, url) in jobs.enumerated() {
                status = "Speichere \(i+1) von \(jobs.count)"
                guard let index = files.firstIndex(where: { $0.url == url }) else { continue }
                do {
                    let output = try await Task.detached(priority: .userInitiated) {
                        try Engine.save(url, folder: folder, strip: remove)
                    }.value
                    files[index].saveError = nil
                    files[index].saved = output
                } catch { files[index].saveError = error.localizedDescription }
            }
            status = ""
            busy = false
            drain()
        }
    }
    func resetOutputs() {
        for i in files.indices {
            files[i].saved = nil
            files[i].saveError = nil
        }
    }
}

struct Badge: View {
    let title: String
    let color: Color
    var body: some View {
        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 4).background(color.opacity(0.09), in: Capsule())
    }
}

struct FileRow: View {
    let f: Finding
    let strip: Bool
    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let thumb = f.thumbnail {
                    Image(decorative: thumb, scale: 2).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(muted)
                }
            }.frame(width: 54, height: 62).background(sand).clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(f.url.lastPathComponent).lineLimit(1).truncationMode(.middle).font(
                        .system(size: 14, weight: .semibold)
                    ).help(f.url.path)
                    if f.failure == nil {
                        Badge(
                            title: f.signed ? (f.verified ? "C2PA · intakt" : "C2PA · ungeprüft") : "Ohne C2PA",
                            color: f.verified ? teal : muted
                        )
                        .help(
                            f.trusted
                                ? "Signatur und Vertrauenskette bestätigt."
                                : "Die Identität des Ausstellers wurde nicht bestätigt.")
                        if f.xmp { Badge(title: "KI in XMP", color: amber) }
                        if f.signedAI { Badge(title: "KI in C2PA", color: amber) }
                    }
                }
                Text(f.note(strip: strip)).font(.system(size: 12)).foregroundStyle(
                    f.failure != nil || f.saveError != nil ? amber : muted
                )
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            Spacer(minLength: 0)
            if let saved = f.saved {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([saved])
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.plain).help("Im Finder zeigen")
            } else {
                Image(systemName: f.available(strip: strip) ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(f.available(strip: strip) ? teal : muted).font(.system(size: 17))
            }
        }.padding(.vertical, 12)
    }
}

struct MainView: View {
    @ObservedObject var model: Model
    @State private var hovering = false
    var empty: Bool { model.files.isEmpty }
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "photo.on.rectangle.angled").font(.system(size: 23, weight: .medium))
                    .foregroundStyle(.white).frame(width: 45, height: 45).background(
                        teal, in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bildspur").font(.system(size: 23, weight: .bold, design: .rounded))
                    Text("KI-Metadaten prüfen und entfernen").foregroundStyle(muted).font(.system(size: 13))
                }
                Spacer()
                Label("Lokal auf deinem Mac", systemImage: "lock").font(.system(size: 12)).foregroundStyle(teal)
            }
            Button(action: model.open) {
                VStack(spacing: 10) {
                    if empty {
                        Image(systemName: "square.and.arrow.down.on.square").font(
                            .system(size: 39, weight: .light)
                        ).foregroundStyle(teal)
                        Text("Bilder hier ablegen").font(.system(size: 21, weight: .semibold, design: .rounded))
                        Text("JPEG und PNG  ·  Mehrfachauswahl möglich").foregroundStyle(muted)
                        Text("Bilder auswählen …").fontWeight(.semibold).foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 9).background(teal, in: Capsule())
                            .padding(.top, 7)
                    } else {
                        Label("Weitere Bilder ablegen oder auswählen …", systemImage: "plus.circle")
                            .fontWeight(.semibold).foregroundStyle(teal)
                    }
                }.frame(maxWidth: .infinity, minHeight: empty ? 210 : 51, maxHeight: empty ? .infinity : 51)
                    .background(teal.opacity(hovering ? 0.13 : 0.045), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16).strokeBorder(
                            teal.opacity(hovering ? 1 : 0.45), style: StrokeStyle(lineWidth: 1.4, dash: [6, 5]))
                    )
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(model.busy)
            if !empty {
                VStack(spacing: 0) {
                    HStack {
                        Text("\(model.files.count) " + (model.files.count == 1 ? "Bild" : "Bilder")).fontWeight(
                            .semibold)
                        Spacer()
                        Button("Liste leeren") {
                            model.files.removeAll()
                            model.strip = false
                        }.buttonStyle(.plain).foregroundStyle(muted).disabled(model.busy)
                    }.padding(.vertical, 12)
                    Divider()
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.files) { f in
                                FileRow(f: f, strip: model.strip)
                                    .contextMenu {
                                        Button("Original im Finder zeigen") {
                                            NSWorkspace.shared.activateFileViewerSelecting([f.url])
                                        }
                                        Button("Aus Liste entfernen") {
                                            model.files.removeAll { $0.url == f.url }
                                        }.disabled(model.busy)
                                    }
                                if f.url != model.files.last?.url { Divider() }
                            }
                        }
                    }.frame(minHeight: 110)
                }.padding(.horizontal, 16).background(Color.white, in: RoundedRectangle(cornerRadius: 14))
            }
            VStack(alignment: .leading, spacing: 11) {
                Picker("Kopien", selection: $model.strip) {
                    Text("C2PA schützen").tag(false)
                    Text("Ohne C2PA exportieren").tag(true)
                }.labelsHidden().pickerStyle(.segmented).disabled(model.busy).onChange(of: model.strip) {
                    _, _ in model.resetOutputs()
                }
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: model.strip ? "exclamationmark.triangle" : "checkmark.shield").font(
                        .system(size: 16))
                    Text(
                        model.strip
                            ? "Kopien verlieren alle eingebetteten Content Credentials inklusive Herkunftsnachweis. Erkannte KI-Felder werden aus dem XMP entfernt."
                            : "Entfernt erkannte KI-Felder aus dem XMP, wenn die Signatur intakt bleibt. Bilder mit KI-Einträgen in der signierten Historie werden übersprungen."
                    )
                    .font(.system(size: 13)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }.foregroundStyle(model.strip ? amber : muted).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                if model.busy {
                    ProgressView().controlSize(.small)
                    Text(model.status).lineLimit(1).truncationMode(.middle)
                } else if !model.saved.isEmpty {
                    Button("\(model.saved.count) gespeichert · Im Finder zeigen") {
                        NSWorkspace.shared.activateFileViewerSelecting(model.saved)
                    }
                    .buttonStyle(.plain).foregroundStyle(teal)
                } else {
                    Text(
                        empty
                            ? "Originale bleiben unverändert."
                            : "\(model.ready.count) von \(model.files.count) bereit"
                    ).foregroundStyle(muted)
                }
                Spacer()
                Button("Kopien speichern …", action: model.export)
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(model.strip ? amber : teal)
                    .disabled(model.busy || model.ready.isEmpty)
            }
        }.padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 22)
            .frame(minWidth: 660, minHeight: 545).background(sand.ignoresSafeArea()).foregroundStyle(ink)
            .preferredColorScheme(.light)
            .onDrop(of: [UTType.fileURL], isTargeted: $hovering) { providers in
                for provider in providers {
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                        guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                        Task { @MainActor in model.add([url]) }
                    }
                }
                return !providers.isEmpty
            }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func application(_ application: NSApplication, open urls: [URL]) { Model.shared.add(urls) }
}
@main struct Bildspur: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body: some Scene {
        Window("Bildspur", id: "main") { MainView(model: Model.shared) }
            .windowStyle(.hiddenTitleBar).defaultSize(width: 730, height: 590)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("Bilder auswählen …") { Model.shared.open() }.keyboardShortcut("o")
                }
            }
    }
}
