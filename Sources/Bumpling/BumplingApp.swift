import AppKit

@main
enum BumplingApp {
    @MainActor
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let app = NSApplication.shared
        let delegate = AppDelegate()
        if arguments.first?.hasPrefix("--") == true {
            app.setActivationPolicy(.accessory)
            Task {
                await DeveloperTools.run(arguments)
                exit(0)
            }
        } else {
            app.delegate = delegate
        }
        app.run()
    }
}
