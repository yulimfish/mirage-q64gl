import Foundation
import Testing

@Test func q64glDistributionDoesNotLinkCompanionCore() throws {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let project = try String(contentsOf: root.appendingPathComponent("Mirage.xcodeproj/project.pbxproj"), encoding: .utf8)
    let modules = try String(contentsOf: root.appendingPathComponent(".gitmodules"), encoding: .utf8)
    let apps = try String(contentsOf: root.appendingPathComponent("App/Views/Inspector/AppsTab.swift"), encoding: .utf8)
    let service = try String(contentsOf: root.appendingPathComponent("App/Model/AstroBoxService.swift"), encoding: .utf8)
    #expect(!project.contains("MIRAGE_ASTROBOX"))
    #expect(!project.contains("-lmirage_astrobox"))
    #expect(!project.contains("Build Companion Core"))
    #expect(!modules.contains("AstroBox"))
    #expect(!apps.contains("Scripts/build-companion-core.sh"))
    #expect(!service.contains("MIRAGE_ASTROBOX"))
}

@Test func qemuBuildRefusesUnpatchedSource() throws {
    let sourceRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let fixture = FileManager.default.temporaryDirectory.appendingPathComponent("q64-builder-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: fixture) }
    let scripts = fixture.appendingPathComponent("Scripts")
    let qemu = fixture.appendingPathComponent("External/qemu-miwear")
    try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: qemu, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: sourceRoot.appendingPathComponent("Scripts/build-qemu.sh"),
                                     to: scripts.appendingPathComponent("build-qemu.sh"))
    try FileManager.default.copyItem(at: sourceRoot.appendingPathComponent("q64gl-qemu-public-base.patch"),
                                     to: fixture.appendingPathComponent("q64gl-qemu-public-base.patch"))
    let marker = fixture.appendingPathComponent("configure-ran")
    let configure = qemu.appendingPathComponent("configure")
    try "#!/bin/sh\n: > '\(marker.path)'\nexit 1\n".write(to: configure, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: configure.path)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = [scripts.appendingPathComponent("build-qemu.sh").path]
    let output = Pipe()
    process.standardOutput = output
    process.standardError = output
    try process.run()
    process.waitUntilExit()
    let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    #expect(process.terminationStatus != 0)
    #expect(!FileManager.default.fileExists(atPath: marker.path))
    #expect(text.contains("Q64GL patch"))
}
