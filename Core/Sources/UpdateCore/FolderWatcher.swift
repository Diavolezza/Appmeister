import CoreServices
import Foundation

/// macOS meldet Änderungen in den Ordnern. Regelmäßiges Nachsehen entfällt damit.
public final class FolderWatcher {
    private final class Box: Sendable {
        let action: @Sendable () -> Void
        init(_ action: @escaping @Sendable () -> Void) { self.action = action }
    }
    private var stream: FSEventStreamRef?

    /// `latency`: So viele Sekunden werden Änderungen gesammelt, bevor eine Meldung kommt.
    public init(_ paths: [String], latency: TimeInterval, action: @escaping @Sendable () -> Void) {
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passRetained(Box(action)).toOpaque(), retain: nil,
                                           release: { info in info.map { Unmanaged<Box>.fromOpaque($0).release() } }, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, _, _, _, _ in
            info.map { Unmanaged<Box>.fromOpaque($0).takeUnretainedValue().action() }
        }, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .global(qos: .utility))
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
