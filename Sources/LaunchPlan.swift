import Foundation

enum DisplayMode: String, CaseIterable, Identifiable {
    case hd = "1280 × 720"
    case fullHD = "1920 × 1080"
    case qhd = "2560 × 1440"
    case ultraHD = "3840 × 2160"
    var id: Self { self }
    var dimensions: (Int, Int) {
        switch self {
        case .hd: (1280, 720)
        case .fullHD: (1920, 1080)
        case .qhd: (2560, 1440)
        case .ultraHD: (3840, 2160)
        }
    }
}

enum AntiAliasing: String, CaseIterable, Identifiable {
    case none, fxaa, fxaa_extreme
    var id: Self { self }
    var label: String {
        switch self {
        case .none: "Desactivado"
        case .fxaa: "FXAA"
        case .fxaa_extreme: "FXAA intenso"
        }
    }
}

struct LaunchPlan {
    static let gameHash = "a1a8fb2d5adefb320497b369c0eb11745c5e3613f11eb3f4e7127cd3dd770141"
    var resolution: DisplayMode = .hd
    var scale = 1
    var aa: AntiAliasing = .none
    var fullscreen = true
    var vsync = true
    var mipBase = true
    var performanceHUD = false
    var language = 1

    static func saved(_ defaults: UserDefaults = .standard) -> LaunchPlan {
        let scale = defaults.integer(forKey: "scale")
        return LaunchPlan(
            resolution: DisplayMode(rawValue: defaults.string(forKey: "resolution") ?? "") ?? .hd,
            scale: scale == 2 ? 2 : 1,
            aa: AntiAliasing(rawValue: defaults.string(forKey: "antiAliasing") ?? "") ?? .none,
            fullscreen: defaults.object(forKey: "fullscreen") == nil || defaults.bool(forKey: "fullscreen"),
            vsync: defaults.object(forKey: "vsync") == nil || defaults.bool(forKey: "vsync"),
            mipBase: defaults.object(forKey: "mipBase") == nil || defaults.bool(forKey: "mipBase"),
            performanceHUD: defaults.bool(forKey: "performanceHUD"),
            language: min(max(defaults.integer(forKey: "language"), 1), 6)
        )
    }

    func arguments(game: URL, home: URL, build: String, backingScale: Double = 1) -> [String] {
        let (width, height) = resolution.dimensions
        let windowWidth = Int((Double(width) / max(backingScale, 1)).rounded())
        let windowHeight = Int((Double(height) / max(backingScale, 1)).rounded())
        return [
            "--title.game_root=\(game.path)", "--title.game_writable=false", "--title.entry=default.xex",
            "--title.metadata_root=\(home.appendingPathComponent("Metadata").path)",
            "--app.config_file=\(home.appendingPathComponent("Controls.toml").path)",
            "--app.user_root=\(home.appendingPathComponent("UserData").path)",
            "--app.cache_root=\(cache(home: home, build: build).path)",
            "--app.log_root=\(home.appendingPathComponent("Logs").path)",
            "--app.single_instance=Dead-Rising-Recompiled", "--kernel.headless=true",
            "--kernel.user_language=\(language)",
            "--ui.title=Dead Rising", "--ui.window_width=\(windowWidth)", "--ui.window_height=\(windowHeight)",
            "--ui.video_mode_width=1280", "--ui.video_mode_height=720", "--ui.fullscreen=\(fullscreen)",
            "--gpu.driver=vulkan", "--gpu.vsync=\(vsync)", "--gpu.vulkan.render_target_path=fsi",
            "--gpu.xenos.readback_memexport=true", "--gpu.xenos.readback_memexport_fast=true",
            "--gpu.xenos.async_shader_compilation=false", "--gpu.vulkan.pipeline_creation_threads=3",
            "--gpu.resolution_scale_x=\(scale)", "--gpu.resolution_scale_y=\(scale)",
            "--gpu.xenos.swap_post_effect=\(aa.rawValue)", "--log.file=true", "--log.level=info"
        ]
    }

    func cache(home: URL, build: String) -> URL {
        home.appendingPathComponent("ShaderCache/\(build)-\(scale)x-mip\(mipBase ? 0 : 1)")
    }

    func environment(overlay: String) -> [String: String] {
        var values = [
            "DR_GAME_LANGUAGE": String(language),
            "DR_QA_FSI_CENTER_COVERAGE": "1",
            "DR_QA_FSI_PIXEL_INTERLOCK": "1",
            "DR_QA_FSI_UNIFORM_QUAD": "1",
            "MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS": "1",
            "MTL_HUD_ENABLED": performanceHUD ? "1" : "0"
        ]
        if mipBase { values["DR_QA_MIP_BASE"] = "1" }
        if !overlay.isEmpty { values["DR_COMPAT_CACHE_OVERLAY"] = overlay }
        return values
    }
}
