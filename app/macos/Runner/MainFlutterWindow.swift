import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Same start size as the Linux runner, centred; macOS remembers the frame
    // the user leaves it at (frame autosave) for the next launch.
    self.title = "Tile Boss"
    self.setContentSize(NSSize(width: 1280, height: 720))
    self.contentMinSize = NSSize(width: 720, height: 480)
    self.center()
    self.setFrameAutosaveName("MainWindow")

    RegisterGeneratedPlugins(registry: flutterViewController)
    OpenFiles.shared.register(
      with: flutterViewController.registrar(forPlugin: "TileBossOpenFiles"))

    super.awakeFromNib()
  }
}

/// Files Finder asks the app to open (double click, drop on the Dock icon),
/// for Dart's `SystemOpenRequests`: kept until Dart asks for them
/// ("pending"), sent as "open" calls after that.
final class OpenFiles: NSObject, FlutterAppLifecycleDelegate {
  static let shared = OpenFiles()

  private var channel: FlutterMethodChannel?
  private var pending: [String] = []
  private var dartReady = false

  func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "tile_boss/files", binaryMessenger: registrar.messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self, call.method == "pending" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(self.pending)
      self.pending = []
      self.dartReady = true
    }
    self.channel = channel
    registrar.addApplicationDelegate(self)
  }

  func handleOpen(_ urls: [URL]) -> Bool {
    let paths = urls.filter { $0.isFileURL }.map { $0.path }
    if paths.isEmpty { return false }
    if dartReady {
      channel?.invokeMethod("open", arguments: paths)
    } else {
      pending += paths
    }
    return true
  }
}
