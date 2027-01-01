import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var monitor: AudioMonitor!
    private var engine: SwitchingEngine!
    private var meter: InputLevelMeter!
    private var statusBarController: StatusBarController!
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        monitor = AudioMonitor()
        engine = SwitchingEngine(configStore: .shared, monitor: monitor)
        meter = InputLevelMeter()

        monitor.onSnapshotUpdate = { [weak self] old, new in
            self?.engine.handleSnapshotUpdate(old: old, new: new)
        }

        monitor.start()
        engine.start()
        BluetoothAudioManager.shared.refreshPairedDevices()

        statusBarController = StatusBarController(
            monitor: monitor,
            engine: engine,
            meter: meter
        ) { [weak self] tab in
            self?.openSettings(tab: tab)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        meter?.stop()
        monitor?.stop()
    }

    private func openSettings(tab: String? = nil) {
        statusBarController?.closePopover()
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(monitor: monitor, engine: engine)
        }
        settingsWindowController?.showAndActivate(tab: tab)
    }
}
