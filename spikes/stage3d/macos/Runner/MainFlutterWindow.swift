import Cocoa
import FlutterMacOS

enum SpikeActivity { static var token: NSObjectProtocol? }

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // The spike measures at a fixed 1280x720 logical stage.
    self.setContentSize(NSSize(width: 1280, height: 720))
    self.styleMask.remove(.resizable)
    self.center()
    // Measurements need the window drawing: keep it above other windows
    // (macOS stops vsync for an occluded window) and opt out of App Nap.
    self.level = .floating
    SpikeActivity.token = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .latencyCritical, .idleDisplaySleepDisabled],
      reason: "stage3d spike measurements")

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
