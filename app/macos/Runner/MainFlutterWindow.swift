import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let targetSize = NSSize(width: 1360, height: 860)
    self.contentViewController = flutterViewController
    self.setContentSize(targetSize)
    self.minSize = NSSize(width: 960, height: 640)
    self.title = "Rupayan SiteSync"
    self.tabbingMode = .disallowed
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
