import AppKit

/// Terminates the current process and re-launches the app.
///
/// This exists specifically to work around a well-known macOS gotcha with
/// Input Monitoring: `IOHIDCheckAccess` caches its result at the process level,
/// so a user who grants the permission mid-session will keep seeing
/// "Not granted" in Mouse Master's UI — no amount of polling can unstick it,
/// only a fresh process reads the new value.
///
/// Why a shell + `open` rather than `NSWorkspace.openApplication` here: launching
/// while the current instance is still alive causes `open` to re-activate the
/// existing process instead of starting a fresh one. Scheduling the launch via
/// `sh -c "sleep … && open …"` and then calling `NSApp.terminate` lets the OS
/// tear down our process first — the child shell survives, waits, and then
/// launches a clean instance. The 0.5s pause is generous for `terminate`'s
/// shutdown and launchd's cleanup on any modern Mac.
public enum AppRelaunch {
    @MainActor
    public static func quitAndRelaunch() {
        let bundlePath = Bundle.main.bundlePath
        let task = Process()
        task.launchPath = "/bin/sh"
        // `$0` receives bundlePath as the shell's positional arg, avoiding any
        // shell-escaping concerns with the embedded path string.
        task.arguments = ["-c", #"sleep 0.5 && /usr/bin/open "$0""#, bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
}
