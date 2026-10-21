import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    // CLOCK_WINDOW=WxH sizes the window, to show that what is captured
    // does not depend on the window.
    if let size = ProcessInfo.processInfo.environment["CLOCK_WINDOW"] {
      let parts = size.split(separator: "x").compactMap { Double($0) }
      if parts.count == 2 {
        self.setFrameAutosaveName("")
        self.setContentSize(NSSize(width: parts[0], height: parts[1]))
      }
    }
  }
}
