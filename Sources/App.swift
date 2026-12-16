import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Keep saturated fills behind white labels, even when accent text gets lighter.
private let tealFill = Color(red: 0.035, green: 0.40, blue: 0.34)
private let amberFill = Color(red: 0.62, green: 0.30, blue: 0.055)

private extension ColorScheme {
    var canvas: Color {
        self == .dark ? Color(red: 0.085, green: 0.105, blue: 0.105) : Color(red: 0.969, green: 0.971, blue: 0.955)
    }
    var panel: Color {
        self == .dark ? Color(red: 0.135, green: 0.16, blue: 0.16) : .white
    }
    var ink: Color {
        self == .dark ? Color(red: 0.93, green: 0.96, blue: 0.95) : Color(red: 0.105, green: 0.195, blue: 0.19)
    }
    var muted: Color {
        self == .dark ? Color(red: 0.70, green: 0.76, blue: 0.75) : Color(red: 0.31, green: 0.38, blue: 0.375)
    }
    var teal: Color {
        self == .dark ? Color(red: 0.38, green: 0.85, blue: 0.74) : tealFill
    }
    var amber: Color {
        self == .dark ? Color(red: 1, green: 0.73, blue: 0.41) : amberFill
    }
}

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
        p.prompt = String(localized: "Add")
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
                status = String(localized: "Checking \(url.lastPathComponent)")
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
        p.prompt = String(localized: "Save Here")
        p.message =
            remove
            ? String(localized: "The copies will contain no embedded Content Credentials.")
            : String(localized: "Choose a folder for the verified copies.")
        guard p.runModal() == .OK, let folder = p.url else { return }
        busy = true
        Task {
            for (i, url) in jobs.enumerated() {
                status = String(localized: "Saving \(i + 1) of \(jobs.count)")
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
    let title: LocalizedStringKey
    let color: Color
    var body: some View {
        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 4).background(color.opacity(0.09), in: Capsule())
    }
}

struct FileRow: View {
    @Environment(\.colorScheme) private var colors
    let f: Finding
    let strip: Bool
    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let thumb = f.thumbnail {
                    Image(decorative: thumb, scale: 2).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(colors.muted)
                }
            }.frame(width: 54, height: 62).background(colors.canvas).clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(f.url.lastPathComponent).lineLimit(1).truncationMode(.middle).font(
                        .system(size: 14, weight: .semibold)
                    ).help(f.url.path)
                    if f.failure == nil {
                        Badge(
                            title: f.signed ? (f.verified ? "C2PA · intact" : "C2PA · unverified") : "No C2PA",
                            color: f.verified ? colors.teal : colors.muted
                        )
                        .help(
                            f.trusted
                                ? "Signature and chain of trust verified."
                                : "The issuer’s identity has not been verified.")
                        if f.xmp { Badge(title: "AI in XMP", color: colors.amber) }
                        if f.signedAI { Badge(title: "AI in C2PA", color: colors.amber) }
                    }
                }
                Text(f.note(strip: strip)).font(.system(size: 12)).foregroundStyle(
                    f.failure != nil || f.saveError != nil ? colors.amber : colors.muted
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
                .buttonStyle(.plain).help("Show in Finder")
            } else {
                Image(systemName: f.available(strip: strip) ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(f.available(strip: strip) ? colors.teal : colors.muted).font(.system(size: 17))
            }
        }.padding(.vertical, 12)
    }
}

struct MainView: View {
    @Environment(\.colorScheme) private var colors
    @ObservedObject var model: Model
    @State private var hovering = false
    var empty: Bool { model.files.isEmpty }
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "photo.on.rectangle.angled").font(.system(size: 23, weight: .medium))
                    .foregroundStyle(.white).frame(width: 45, height: 45).background(
                        tealFill, in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 2) {
                    Text("EditSift").font(.system(size: 23, weight: .bold, design: .rounded))
                    Text("Check and remove AI metadata").foregroundStyle(colors.muted).font(.system(size: 13))
                }
                Spacer()
                Label("Runs locally on your Mac", systemImage: "lock").font(.system(size: 12)).foregroundStyle(colors.teal)
            }
            Button(action: model.open) {
                VStack(spacing: 10) {
                    if empty {
                        Image(systemName: "square.and.arrow.down.on.square").font(
                            .system(size: 39, weight: .light)
                        ).foregroundStyle(colors.teal)
                        Text("Drop images here").font(.system(size: 21, weight: .semibold, design: .rounded))
                        Text("JPEG and PNG  ·  Select one or more images").foregroundStyle(colors.muted)
                        Text("Choose Images…").fontWeight(.semibold).foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 9).background(tealFill, in: Capsule())
                            .padding(.top, 7)
                    } else {
                        Label("Drop or choose more images…", systemImage: "plus.circle")
                            .fontWeight(.semibold).foregroundStyle(colors.teal)
                    }
                }.frame(maxWidth: .infinity, minHeight: empty ? 210 : 51, maxHeight: empty ? .infinity : 51)
                    .background(colors.teal.opacity(hovering ? 0.13 : 0.045), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16).strokeBorder(
                            colors.teal.opacity(hovering ? 1 : 0.45), style: StrokeStyle(lineWidth: 1.4, dash: [6, 5]))
                    )
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(model.busy)
            if !empty {
                VStack(spacing: 0) {
                    HStack {
                        Text(model.files.count == 1 ? "1 image" : "\(model.files.count) images")
                            .fontWeight(.semibold)
                        Spacer()
                        Button("Clear List") {
                            model.files.removeAll()
                            model.strip = false
                        }.buttonStyle(.plain).foregroundStyle(colors.muted).disabled(model.busy)
                    }.padding(.vertical, 12)
                    Divider()
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.files) { f in
                                FileRow(f: f, strip: model.strip)
                                    .contextMenu {
                                        Button("Show Original in Finder") {
                                            NSWorkspace.shared.activateFileViewerSelecting([f.url])
                                        }
                                        Button("Remove from List") {
                                            model.files.removeAll { $0.url == f.url }
                                        }.disabled(model.busy)
                                    }
                                if f.url != model.files.last?.url { Divider() }
                            }
                        }
                    }.frame(minHeight: 110)
                }.padding(.horizontal, 16).background(colors.panel, in: RoundedRectangle(cornerRadius: 14))
            }
            VStack(alignment: .leading, spacing: 11) {
                Picker("Copies", selection: $model.strip) {
                    Text("Protect C2PA").tag(false)
                    Text("Export Without C2PA").tag(true)
                }.labelsHidden().pickerStyle(.segmented).disabled(model.busy).onChange(of: model.strip) {
                    _, _ in model.resetOutputs()
                }
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: model.strip ? "exclamationmark.triangle" : "checkmark.shield").font(
                        .system(size: 16))
                    Text(
                        model.strip
                            ? "Removes all embedded Content Credentials, including proof of origin, and detected AI fields in XMP from the copies."
                            : "Removes detected AI fields from XMP if the signature stays intact. Skips images with AI edits in their signed history."
                    )
                    .font(.system(size: 13)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }.foregroundStyle(model.strip ? colors.amber : colors.muted).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                if model.busy {
                    ProgressView().controlSize(.small)
                    Text(model.status).lineLimit(1).truncationMode(.middle)
                } else if !model.saved.isEmpty {
                    Button("\(model.saved.count) saved · Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting(model.saved)
                    }
                    .buttonStyle(.plain).foregroundStyle(colors.teal)
                } else {
                    Text(
                        empty
                            ? "Originals stay unchanged."
                            : "\(model.ready.count) of \(model.files.count) ready"
                    ).foregroundStyle(colors.muted)
                }
                Spacer()
                Button("Save Copies…", action: model.export)
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(model.strip ? amberFill : tealFill)
                    .disabled(model.busy || model.ready.isEmpty)
            }
        }.padding(.horizontal, 26).padding(.top, 14).padding(.bottom, 22)
            .frame(minWidth: 660, minHeight: 545).background(colors.canvas.ignoresSafeArea()).foregroundStyle(colors.ink)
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
@main struct EditSift: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body: some Scene {
        Window("EditSift", id: "main") { MainView(model: Model.shared) }
            .windowStyle(.hiddenTitleBar).defaultSize(width: 730, height: 590)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("Choose Images…") { Model.shared.open() }.keyboardShortcut("o")
                }
            }
    }
}
