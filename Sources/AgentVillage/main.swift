import AppKit

let launch = LaunchOptions.parse(CommandLine.arguments)
let app = NSApplication.shared
let delegate = AppDelegate(opts: launch)
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
