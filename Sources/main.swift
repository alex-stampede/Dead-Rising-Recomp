import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class LauncherModel: ObservableObject {
    let home = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Dead Rising Recompiled")
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    nonisolated static let gameID = "local.deadrising.game"
    @Published var busy = false
    private var started = false
    @Published var running = false
    @Published var progress: Double?
    @Published var status = ""
    @Published var error: String?
    @Published var pendingUpdate: UpdateManifest?
    @Published var gamePath: String
    private let expectedFiles = GameInstallation.bundledFiles()

    var installation: GameInstallation { GameInstallation(home: home, expectedFiles: expectedFiles) }

    init() {
        let preferences = UserDefaults.standard
        let localGame = Bundle.main.object(forInfoDictionaryKey: "DRLocalGamePath") as? String
        let installed = home.appendingPathComponent("Game").path
        let remembered = preferences.string(forKey: "gamePath") ?? localGame ?? ""
        gamePath = fm.fileExists(atPath: installed) ? installed :
            (fm.fileExists(atPath: remembered) ? remembered : "")
        running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.gameID).isEmpty
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] notification in
            guard (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                      .bundleIdentifier == Self.gameID else { return }
            Task { @MainActor in
                self?.running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.gameID).isEmpty
                self?.status = self?.running == true ? "Game is running" : ""
            }
        }
    }

    func prepare(_ plan: LaunchPlan) throws {
        for folder in ["UserData", "Metadata", "Logs", "Updates", "Backups"] {
            try fm.createDirectory(at: home.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try fm.createDirectory(at: plan.cache(home: home, build: build), withIntermediateDirectories: true)
        let controls = home.appendingPathComponent("Controls.toml")
        if !fm.fileExists(atPath: controls.path),
           let defaults = Bundle.main.url(forResource: "Controls", withExtension: "toml") {
            try fm.copyItem(at: defaults, to: controls)
        }
    }

    func chooseGame() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose the Dead Rising folder to copy into Application Support."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        installGame(.folder(url))
    }

    func importISO() {
        let panel = NSOpenPanel()
        if let iso = UTType(filenameExtension: "iso") { panel.allowedContentTypes = [iso] }
        panel.message = "Choose the Dead Rising ISO to install into Application Support."
        guard panel.runModal() == .OK, let image = panel.url else { return }
        installGame(.iso(image))
    }

    private func installGame(_ source: GameInstallation.Source, playAfter: Bool = false) {
        guard !busy, !running else { return }
        let installation = self.installation
        busy = true
        progress = 0
        status = "Installing game files…"
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    var lastPercent = -1
                    try installation.install(from: source) { fraction in
                        let percent = fraction.map { Int($0 * 100) } ?? 101
                        guard percent != lastPercent else { return }
                        lastPercent = percent
                        Task { @MainActor in
                            guard self.busy, self.status == "Installing game files…" else { return }
                            self.progress = fraction
                        }
                    }
                }.value
                gamePath = installation.game.path
                UserDefaults.standard.set(gamePath, forKey: "gamePath")
                status = "Game installed in Application Support"
            } catch {
                self.error = error.localizedDescription
                status = ""
            }
            progress = nil
            busy = false
            if playAfter, error == nil { play() }
        }
    }

    func start(automaticUpdates: Bool) {
        guard !started else { return }
        started = true
        if CommandLine.arguments.contains("--play") {
            play()
        } else if automaticUpdates && Updates.available && !running {
            checkUpdates()
        }
    }

    func play() {
        let plan = LaunchPlan.saved()
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.gameID).first {
            app.activate()
            NSApp.terminate(nil)
            return
        }
        guard !gamePath.isEmpty else { chooseGame(); return }
        do {
            let game = URL(fileURLWithPath: gamePath, isDirectory: true)
            if game.standardizedFileURL.path != installation.game.standardizedFileURL.path {
                installGame(.folder(game), playAfter: true)
                return
            }
            try installation.verify(game)
            try prepare(plan)
            guard let runtime = Bundle.main.url(forResource: "Game", withExtension: "app") else {
                throw Failure("The game runtime is missing from the app.")
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            let screen = NSApp.keyWindow?.screen ?? NSScreen.main
            let backingScale = screen?.backingScaleFactor ?? 1
            config.arguments = plan.arguments(game: game, home: home, build: build, backingScale: backingScale)
            var environment = plan.environment(overlay: game.path)
            environment["DYLD_INSERT_LIBRARIES"] = runtime.appendingPathComponent(
                "Contents/MacOS/libDeadRisingOptions.dylib").path
            environment["DR_LAUNCHER_PATH"] = Bundle.main.bundleURL.path
            config.environment = environment
            busy = true
            status = "Starting Dead Rising…"
            NSApp.setActivationPolicy(.accessory)
            NSWorkspace.shared.openApplication(at: runtime, configuration: config) { [weak self] app, error in
                Task { @MainActor in
                    if app != nil && error == nil {
                        NSApp.terminate(nil)
                        return
                    }
                    NSApp.setActivationPolicy(.regular)
                    self?.busy = false
                    self?.status = ""
                    self?.error = error?.localizedDescription ?? "Could not open the game."
                }
            }
        } catch { self.error = error.localizedDescription; status = "" }
    }

    func checkUpdates() {
        busy = true
        status = "Checking for updates…"
        Task {
            defer { busy = false }
            do {
                if let release = try await Updates.latest(), Updates.newer(release.build, than: build) {
                    pendingUpdate = release
                    status = "Version \(release.version) available"
                } else {
                    status = "You’re up to date"
                }
            } catch { self.error = error.localizedDescription; status = "" }
        }
    }

    func installUpdate() {
        guard let release = pendingUpdate, !running else { return }
        pendingUpdate = nil
        busy = true
        Task {
            do {
                let host = ProcessInfo.processInfo.operatingSystemVersion
                let version = "\(host.majorVersion).\(host.minorVersion).\(host.patchVersion)"
                guard version.compare(release.minimumSystem, options: .numeric) != .orderedAscending else {
                    throw Failure("This update requires macOS \(release.minimumSystem).")
                }
                let app = try await Updates.stage(release) { value, text in
                    Task { @MainActor in self.progress = value / 100; self.status = text }
                }
                let target = Bundle.main.bundleURL
                guard fm.isWritableFile(atPath: target.deletingLastPathComponent().path),
                      let bundledHelper = Bundle.main.url(forResource: "ApplyUpdate", withExtension: nil) else {
                    NSWorkspace.shared.activateFileViewerSelecting([app])
                    throw Failure("The app cannot be replaced from this location.")
                }
                let helper = app.deletingLastPathComponent().appendingPathComponent("ApplyUpdate")
                try fm.copyItem(at: bundledHelper, to: helper)
                let task = Process()
                task.executableURL = helper
                task.arguments = [app.path, target.path, String(ProcessInfo.processInfo.processIdentifier),
                                  home.appendingPathComponent("Backups").path]
                try task.run()
                NSApp.terminate(nil)
            } catch {
                self.error = error.localizedDescription
                progress = nil
                busy = false
                status = ""
            }
        }
    }
}

struct LauncherView: View {
    @StateObject private var model = LauncherModel()
    @AppStorage("automaticUpdates") private var automaticUpdates = true

    var body: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                artwork("Background", "jpg").resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            }
            LinearGradient(colors: [.black.opacity(0.08), .black.opacity(0.94)],
                           startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 15) {
                artwork("Logo", "png").resizable().scaledToFit().frame(width: 425)
                    .accessibilityLabel("Dead Rising")
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 14)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(model.gamePath.isEmpty ? "Select your game files" : "Dead Rising")
                            .font(.headline)
                        Spacer()
                        Text("v\(model.version)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    if !model.status.isEmpty { Text(model.status).font(.callout) }
                    if let progress = model.progress { ProgressView(value: progress).tint(.cyan) }
                    if let update = model.pendingUpdate {
                        Text(update.notes).font(.callout).lineLimit(4)
                        Button("Install version \(update.version)", action: model.installUpdate)
                            .disabled(model.running || model.busy)
                    }
                    HStack {
                        Menu("Game Files") {
                            Button("Choose Folder…", action: model.chooseGame)
                            Button("Import ISO…", action: model.importISO)
                        }
                        Menu("Updates") {
                            Button("Check for Updates", action: model.checkUpdates)
                                .disabled(!Updates.available || model.running)
                            Toggle("Check on Launch", isOn: $automaticUpdates).disabled(!Updates.available)
                            if !Updates.available { Text("Update channel unavailable") }
                        }
                        Spacer()
                        Button(action: model.play) {
                            Label(model.running ? "Return to Game" : "Play", systemImage: "play.fill")
                                .font(.headline).padding(.horizontal, 26).padding(.vertical, 6)
                        }.buttonStyle(.borderedProminent).tint(.cyan).foregroundStyle(.black)
                            .keyboardShortcut(.defaultAction)
                    }.disabled(model.busy)
                }
                .padding(20)
                .background(Color(red: 0.035, green: 0.07, blue: 0.09).opacity(0.94),
                            in: RoundedRectangle(cornerRadius: 14))
            }.padding(26)
        }
        .frame(width: 860, height: 525)
        .preferredColorScheme(.dark)
        .onAppear { model.start(automaticUpdates: automaticUpdates) }
        .alert("Dead Rising", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }

    private func artwork(_ name: String, _ ext: String) -> Image {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let image = NSImage(contentsOf: url) else { return Image(systemName: "gamecontroller") }
        return Image(nsImage: image)
    }
}

struct DeadRisingApp: App {
    var body: some Scene {
        Window("Dead Rising Recompiled", id: "launcher") { LauncherView() }
            .windowResizability(.contentSize)
            .defaultPosition(.center)
    }
}

if CommandLine.arguments.contains("--print-launch-plan") {
    let plan = LaunchPlan(resolution: .fullHD, scale: 2, aa: .fxaa, fullscreen: true)
    let output = plan.arguments(game: URL(fileURLWithPath: "/tmp/Game"), home: URL(fileURLWithPath: "/tmp/DR"), build: "1")
    print(output.joined(separator: "\n"))
    print(plan.environment(overlay: "/tmp/Overlay").sorted(by: { $0.key < $1.key }))
} else {
    DeadRisingApp.main()
}
