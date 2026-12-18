import AppKit

let application = NSApplication.shared

// Headless smoke test of the non-UI logic: `MacBookCoach --selftest`
if CommandLine.arguments.contains("--selftest") {
    exit(SelfTest.run() ? 0 : 1)
}

// Controleblad met de ingebouwde sprites: `MacBookCoach --dump-sprites [map]`
if let index = CommandLine.arguments.firstIndex(of: "--dump-sprites") {
    let target = CommandLine.arguments.count > index + 1 ? CommandLine.arguments[index + 1] : nil
    SpriteDump.run(directory: target)
    exit(0)
}

// Schermen naar PNG's zonder de app te starten: `MacBookCoach --uitest [map]`
if let index = CommandLine.arguments.firstIndex(of: "--uitest") {
    let target = CommandLine.arguments.count > index + 1 ? CommandLine.arguments[index + 1] : nil
    UITest.run(directory: target)
    exit(0)
}

// Het Liquid Glass-paneel live renderen (met run loop, zoals het echt is):
// `MacBookCoach --glas [map]`
if let index = CommandLine.arguments.firstIndex(of: "--glas") {
    let target = CommandLine.arguments.count > index + 1 ? CommandLine.arguments[index + 1] : nil
    GlassPreview.run(directory: target)
    exit(0)
}

// Bijwerkscript los schrijven: `MacBookCoach --dump-updater [map]`
if let index = CommandLine.arguments.firstIndex(of: "--dump-updater") {
    let target = CommandLine.arguments.count > index + 1 ? CommandLine.arguments[index + 1] : nil
    UpdateScriptDump.run(directory: target)
    exit(0)
}

let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
