// Better than Scanify: drop images, press Convert, get scan-style PDFs.
// One PDF per image or all in one, fully offline. The scanning itself is
// Sources/Scanner/scanner.swift, bundled inside the app by build.sh.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"]

enum Status { case waiting, working, done, failed }

struct Item: Identifiable {
    let id = UUID()
    let url: URL
    let date: Date
    var override: String? = nil   // name typed into the row, wins over the template
    var status: Status = .waiting
    var note = ""
    var naming: NamingInput { NamingInput(filename: url.deletingPathExtension().lastPathComponent, date: date) }
}

// Never overwrite: "name.pdf", then "name 2.pdf", "name 3.pdf" ...
func unique(_ url: URL) -> URL {
    let fm = FileManager.default
    guard fm.fileExists(atPath: url.path) else { return url }
    let base = url.deletingPathExtension().lastPathComponent
    let dir = url.deletingLastPathComponent()
    var n = 2
    while true {
        let candidate = dir.appendingPathComponent("\(base) \(n).pdf")
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        n += 1
    }
}

// Runs the bundled scanner. Returns (ok, note for the row).
func runScanner(_ scanner: URL, _ inputs: [URL], _ out: URL, crop: Bool) -> (Bool, String) {
    let p = Process()
    p.executableURL = scanner
    p.arguments = ["--a4"] + (crop ? [] : ["--no-crop"]) + inputs.map(\.path) + ["-o", out.path]
    let outPipe = Pipe(), errPipe = Pipe()
    p.standardOutput = outPipe
    p.standardError = errPipe
    do { try p.run() } catch { return (false, error.localizedDescription) }
    let stdout = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let stderr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    p.waitUntilExit()
    guard p.terminationStatus == 0 else {
        return (false, stderr.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "error: ", with: ""))
    }
    var note = "Saved as " + out.lastPathComponent
    if crop && stdout.contains("no document edge found") { note += "  (no paper edge found, kept the whole image)" }
    return (true, note)
}

final class Model: ObservableObject {
    @Published var items: [Item] = []
    @Published var combine = false
    @Published var cropPaper = true
    @Published var outDir: URL? = nil
    @Published var running = false
    @Published var outputs: [URL] = []
    @Published var message = ""
    @Published var template: NamingTemplate = .filename
    @Published var customText = ""
    @Published var startNumber = 1

    // Name (without .pdf) each image's PDF will get.
    func plannedName(_ item: Item) -> String {
        if let o = item.override, !sanitized(o).isEmpty { return sanitized(o) }
        let index = items.firstIndex(where: { $0.id == item.id }) ?? 0
        return pdfName(template, item.naming, index: index, total: items.count, custom: customText, start: startNumber)
    }

    func combinedName() -> String {
        let first = items.first?.naming ?? NamingInput(filename: "IMG_4510", date: Date())
        return combinedPdfName(template, first: first, custom: customText)
    }

    var exampleName: String {
        if combine { return combinedName() + ".pdf" }
        if let first = items.first { return plannedName(first) + ".pdf" }
        return pdfName(template, NamingInput(filename: "IMG_4510", date: Date()), index: 0,
                       total: 1, custom: customText, start: startNumber) + ".pdf"
    }

    func rename(_ id: UUID, _ text: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].override = text
    }

    func resetName(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].override = nil
    }

    func add(_ urls: [URL]) {
        guard !running else { return }
        let fm = FileManager.default
        var found: [URL] = []
        var skipped = 0
        for u in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: u.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                let kids = (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil,
                                                        options: [.skipsHiddenFiles])) ?? []
                found += kids.filter { imageExts.contains($0.pathExtension.lowercased()) }
            } else if imageExts.contains(u.pathExtension.lowercased()) {
                found.append(u)
            } else {
                skipped += 1
            }
        }
        let have = Set(items.map { $0.url.standardizedFileURL })
        let fresh = found.filter { !have.contains($0.standardizedFileURL) }
        items = (items + fresh.map { Item(url: $0, date: captureDate($0)) }).sorted {
            $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
        }
        outputs = []
        message = skipped > 0 ? "Skipped \(skipped) file\(skipped == 1 ? "" : "s") that are not images" : ""
    }

    func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.image, .folder]
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func pickOutDir() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Here"
        if panel.runModal() == .OK { outDir = panel.url }
    }

    func clear() {
        guard !running else { return }
        items = []
        outputs = []
        message = ""
    }

    private func set(_ id: UUID, _ status: Status, _ note: String = "") {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].status = status
        items[i].note = note
    }

    func convert() {
        guard !running, !items.isEmpty else { return }
        guard let scanner = Bundle.main.url(forResource: "scanner", withExtension: nil) else {
            message = "The scanner is missing from the app. Rebuild it with ./build.sh"
            return
        }
        running = true
        outputs = []
        message = ""
        for i in items.indices { items[i].status = .waiting; items[i].note = "" }
        let batch = items, combine = self.combine, crop = self.cropPaper, outDir = self.outDir
        let names = Dictionary(uniqueKeysWithValues: items.map { ($0.id, plannedName($0)) })
        let oneName = combinedName()

        DispatchQueue.global(qos: .userInitiated).async {
            var made: [URL] = []
            var failures = 0
            if combine {
                let dir = outDir ?? batch[0].url.deletingLastPathComponent()
                let out = unique(dir.appendingPathComponent(oneName + ".pdf"))
                DispatchQueue.main.sync { batch.forEach { self.set($0.id, .working) } }
                let (ok, note) = runScanner(scanner, batch.map(\.url), out, crop: crop)
                if ok { made.append(out) } else { failures = batch.count }
                DispatchQueue.main.sync {
                    for (n, item) in batch.enumerated() {
                        self.set(item.id, ok ? .done : .failed, ok ? "page \(n + 1) " + note : note)
                    }
                }
            } else {
                for item in batch {
                    DispatchQueue.main.sync { self.set(item.id, .working) }
                    let dir = outDir ?? item.url.deletingLastPathComponent()
                    let out = unique(dir.appendingPathComponent((names[item.id] ?? "Scan") + ".pdf"))
                    let (ok, note) = runScanner(scanner, [item.url], out, crop: crop)
                    if ok { made.append(out) } else { failures += 1 }
                    DispatchQueue.main.sync { self.set(item.id, ok ? .done : .failed, note) }
                }
            }
            DispatchQueue.main.async {
                self.outputs = made
                self.running = false
                let pdfs = "\(made.count) PDF\(made.count == 1 ? "" : "s") made"
                self.message = failures > 0 ? "\(pdfs), \(failures) failed" : pdfs
            }
        }
    }
}

struct Row: View {
    @ObservedObject var model: Model
    let item: Item
    var body: some View {
        HStack(spacing: 10) {
            Group {
                switch item.status {
                case .waiting: Image(systemName: "circle").foregroundColor(.secondary)
                case .working: ProgressView().controlSize(.small)
                case .done: Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                case .failed: Image(systemName: "xmark.octagon.fill").foregroundColor(.red)
                }
            }
            .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                if !model.combine {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.turn.down.right").font(.caption).foregroundColor(.secondary)
                        TextField("PDF name", text: Binding(
                            get: { item.override ?? model.plannedName(item) },
                            set: { model.rename(item.id, $0) }))
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 300)
                            .disabled(model.running)
                        Text(".pdf").foregroundColor(.secondary)
                        if item.override != nil {
                            Button { model.resetName(item.id) } label: {
                                Image(systemName: "arrow.uturn.backward.circle")
                            }
                            .buttonStyle(.borderless)
                            .help("Use the naming template again")
                        }
                    }
                }
                if !item.note.isEmpty {
                    Text(item.note).font(.caption)
                        .foregroundColor(item.status == .failed ? .red : .secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            Text(item.url.deletingLastPathComponent().lastPathComponent)
                .font(.caption).foregroundColor(.secondary).lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

struct ContentView: View {
    @ObservedObject var model: Model
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(hover ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor))
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(hover ? Color.accentColor : Color.secondary.opacity(0.35),
                                  style: StrokeStyle(lineWidth: 2, dash: model.items.isEmpty ? [7, 5] : []))
                if model.items.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.viewfinder").font(.system(size: 46, weight: .light))
                            .foregroundColor(.secondary)
                        Text("Drop images here").font(.title2)
                        Text("Photos of documents, screenshots, or a whole folder")
                            .foregroundColor(.secondary)
                        Button("Add Files…") { model.pickFiles() }.padding(.top, 4)
                    }
                } else {
                    List(model.items) { Row(model: model, item: $0) }
                        .listStyle(.inset)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(3)
                }
            }
            .frame(minHeight: 280)
            .dropDestination(for: URL.self) { urls, _ in
                model.add(urls)
                return true
            } isTargeted: { hover = $0 }

            Picker("Output:", selection: $model.combine) {
                Text("One PDF per image").tag(false)
                Text("All images in one PDF").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 420)

            GroupBox {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        Text("Rename to:").gridColumnAlignment(.trailing)
                        Picker("Rename to", selection: $model.template) {
                            ForEach(NamingTemplate.allCases) { Text($0.label).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 280)
                    }
                    GridRow {
                        Text("Custom Text:")
                        HStack {
                            TextField("e.g. Bank Statement", text: $model.customText)
                                .frame(width: 240)
                                .disabled(!model.template.usesCustomText)
                            Text("Start Number:")
                                .foregroundColor(model.template.usesSequence && !model.combine ? .primary : .secondary)
                                .fixedSize()
                                .padding(.leading, 8)
                            TextField("1", value: $model.startNumber, format: .number)
                                .frame(width: 56)
                                .disabled(!model.template.usesSequence || model.combine)
                        }
                    }
                    GridRow {
                        Text("Example:")
                        Text(model.exampleName).foregroundColor(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text("File Naming").font(.headline)
            }
            .disabled(model.running)

            Toggle("Find the paper edges and straighten the page (turn off for screenshots)",
                   isOn: $model.cropPaper)

            HStack {
                Text("Save to:")
                Text(model.outDir?.path ?? "Same folder as each image")
                    .foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer()
                if model.outDir != nil { Button("Reset") { model.outDir = nil } }
                Button("Choose…") { model.pickOutDir() }
            }

            Divider()

            HStack {
                Button("Add Files…") { model.pickFiles() }.disabled(model.running)
                Button("Clear") { model.clear() }.disabled(model.running || model.items.isEmpty)
                Text(model.message).foregroundColor(.secondary).lineLimit(1)
                Spacer()
                if !model.outputs.isEmpty && !model.running {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(model.outputs) }
                }
                Button(model.running ? "Converting…" : "Convert \(model.items.count) Image\(model.items.count == 1 ? "" : "s")") {
                    model.convert()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.running || model.items.isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 700, minHeight: 660)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let model = Model()
    // Images dropped on the Dock icon or opened with "Open With" land in the list.
    func application(_ application: NSApplication, open urls: [URL]) { AppDelegate.model.add(urls) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct BetterThanScanifyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("Better than Scanify", id: "main") { ContentView(model: AppDelegate.model) }
            .windowResizability(.contentMinSize)
    }
}
