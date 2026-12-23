import Foundation
import UIKit
#if IOS27
import BackgroundTasks
#endif

/// What this phone can take on at once.
enum Machine {
    /// 8 GB of memory or more (iPhone 15 Pro and later): several full camera photos can be open together.
    static let roomy = ProcessInfo.processInfo.physicalMemory >= 7_500_000_000
}

/// Keeps a request going after the owner leaves the app.
///
/// iOS gives any app about half a minute; when it runs out the time is handed back (the request then fails and says
/// so), because iOS stops an app that keeps it past the end. The iOS 27 build also asks for a "continued" task: the
/// request then runs to its end, shown on the Lock Screen and in the Dynamic Island with a bar and a way to stop it.
@MainActor
final class BackgroundTime {
    /// What the Lock Screen says while the work goes on. Anyone can read it there, so: no place, no occasion.
    struct Shown {
        var title: String
        var subtitle: String
        /// Roughly how long the work takes, in seconds (for the bar).
        var expected: Double
    }

    /// What a waiting screen says about leaving: more only once iOS has agreed to let the work run on.
    static func leaving(_ runsOn: Bool) -> String {
        runsOn ? "You can leave the app: it carries on, and the Lock Screen shows how far it is." : "You can leave this screen."
    }

    private var id: UIBackgroundTaskIdentifier = .invalid
    /// The owner stopped it on the Lock Screen (or iOS did) while the app was away.
    private(set) var stopped = false
    #if IOS27
    private var continued: ContinuedTask?
    #endif

    /// `shown`: only for work the owner has just started, which is the only work iOS lets run on. `runsOn` is told when
    /// iOS has agreed to that, and when that is over. `stop` is called when the work has to end while the app is away
    /// (stopped on the Lock Screen, or by iOS).
    init(_ name: String, shown: Shown? = nil, runsOn: @escaping (Bool) -> Void = { _ in }, stop: @escaping () -> Void = {}) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [self] in handBack() }
        #if IOS27
        if let s = shown {
            continued = ContinuedTask(s, runsOn: runsOn) { [weak self] in
                self?.stopped = true
                stop()
            }
        }
        #endif
    }

    /// The step the work is at.
    func say(_ subtitle: String) {
        #if IOS27
        continued?.say(subtitle)
        #endif
    }

    /// How far the work is at least, where that is known (0 to 1).
    func reached(_ fraction: Double) {
        #if IOS27
        continued?.reached(fraction)
        #endif
    }

    func end(ok: Bool = true) {
        #if IOS27
        continued?.finish(ok: ok)
        continued = nil
        #endif
        handBack()
    }

    private func handBack() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

#if IOS27
/// One BGContinuedProcessingTask, from asking for it to its end. The work itself never waits for it: when iOS says no
/// (the simulator, too many at once), the work runs as it always did.
@MainActor
final class ContinuedTask {
    /// "com.cobradarsh.vastra.stylist.", from the identifiers permitted in Info.plist.
    private static let prefix: String? = {
        let allowed = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        return allowed?.first { $0.hasSuffix(".*") }.map { String($0.dropLast()) }
    }()

    private let identifier: String
    private let title: String
    private var subtitle: String
    private let expected: Double
    private let started = Date()
    private var least = 0.0
    private let runsOn: (Bool) -> Void
    private let stop: () -> Void
    private var task: BGContinuedProcessingTask?
    private var beat: Task<Void, Never>?
    private var over = false

    /// Nil when iOS will not have it. (It can still say no a moment later; nothing then happens.)
    init?(_ s: BackgroundTime.Shown, runsOn: @escaping (Bool) -> Void, stop: @escaping () -> Void) {
        guard let prefix = ContinuedTask.prefix, UIApplication.shared.applicationState != .background else { return nil }
        // A name of its own for every run: iOS ends an app that registers one twice.
        identifier = prefix + UUID().uuidString.lowercased()
        title = s.title
        subtitle = s.subtitle
        expected = s.expected
        self.runsOn = runsOn
        self.stop = stop
        let taken = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
            MainActor.assumeIsolated {
                // The work was already done when iOS got round to it.
                guard let self = self, !self.over, let t = task as? BGContinuedProcessingTask else {
                    task.setTaskCompleted(success: true)
                    return
                }
                self.begin(t)
            }
        }
        guard taken else {
            Diag.log("continued: not permitted")
            return nil
        }
        // Apple: not on the main thread. (The older `submit` keeps some refusals to itself.)
        let name = identifier, line = title, step = subtitle
        DispatchQueue.global(qos: .userInitiated).async {
            BGTaskScheduler.shared.submitTaskRequest(BGContinuedProcessingTaskRequest(identifier: name, title: line, subtitle: step)) { error in
                Diag.log(error.map { "continued: refused, \($0)" } ?? "continued: asked")
            }
        }
    }

    private func begin(_ t: BGContinuedProcessingTask) {
        Diag.log("continued: running after \(Int(Date().timeIntervalSince(started))) s")
        task = t
        t.progress.totalUnitCount = 1_000_000
        t.expirationHandler = { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.expired() } }
        }
        t.updateTitle(title, subtitle: subtitle)
        // iOS ends a task whose bar stands still.
        beat = Task { [weak self] in
            while !Task.isCancelled {
                self?.move()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        runsOn(true)
    }

    private func move() {
        guard let p = task?.progress else { return }
        let guess = Estimate.progress(after: Date().timeIntervalSince(started), expected: expected)
        let units = Int64(max(guess, least * 0.97) * Double(p.totalUnitCount))
        p.completedUnitCount = min(max(units, p.completedUnitCount + 1), p.totalUnitCount - 1)
    }

    func say(_ s: String) {
        guard s != subtitle else { return }
        subtitle = s
        task?.updateTitle(title, subtitle: s)
    }

    func reached(_ fraction: Double) {
        least = max(least, min(1, fraction))
        move()
    }

    private func expired() {
        guard task != nil else { return }
        let here = UIApplication.shared.applicationState == .active
        Diag.log("continued: ended by iOS or its owner after \(Int(Date().timeIntervalSince(started))) s, app in front \(here)")
        close(ok: false)
        // Back in the app the work can simply go on; away from it there is no more time.
        if !here { stop() }
    }

    func finish(ok: Bool) {
        guard !over else { return }
        over = true
        if task == nil { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier) }
        close(ok: ok)
    }

    private func close(ok: Bool) {
        beat?.cancel()
        beat = nil
        guard let t = task else { return }
        task = nil
        runsOn(false)
        if ok { t.progress.completedUnitCount = t.progress.totalUnitCount }
        t.setTaskCompleted(success: ok)
        Diag.log("continued: completed ok=\(ok) after \(Int(Date().timeIntervalSince(started))) s")
    }
}
#endif
