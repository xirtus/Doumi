internal import Foundation
internal import CoreServices

// MARK: - Logger

public enum Logger {
    private static let stateLock = NSLock()
    nonisolated(unsafe) private static var _level: LogLevel = .info
    nonisolated(unsafe) private static var _sink: (@Sendable (String) -> Void)? = nil

    public static var level: LogLevel {
        get { stateLock.withLock { _level } }
        set { stateLock.withLock { _level = newValue } }
    }
    public static var sink: (@Sendable (String) -> Void)? {
        get { stateLock.withLock { _sink } }
        set { stateLock.withLock { _sink = newValue } }
    }

    public static func debug(_ msg: String) { emit(msg, level: .debug, tag: "DEBUG") }
    public static func info (_ msg: String) { emit(msg, level: .info,  tag: "     ") }
    public static func warn (_ msg: String) { emit(msg, level: .warn,  tag: "WARN ") }
    public static func error(_ msg: String) { emit(msg, level: .error, tag: "ERROR") }

    private static func emit(_ msg: String, level req: LogLevel, tag: String) {
        let (lvl, s) = stateLock.withLock { (_level, _sink) }
        guard lvl <= req else { return }
        let ts = Date.now.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
        let line = "[\(ts)] \(tag) \(msg)"
        print(line)
        s?(line)
    }
}

// MARK: - DirectoryWatcher

public final class DirectoryWatcher: @unchecked Sendable {
    private let engine: Engine
    private let watchers: [WatcherConfig]
    private let debounceInterval: TimeInterval = 0.5
    private let stateLock = NSLock()
    private var streams: [FSEventStreamRef] = []
    private var lastSeen: [String: Date] = [:]

    public init(engine: Engine, watchers: [WatcherConfig]) {
        self.engine = engine; self.watchers = watchers
    }

    /// Set up FSEvent streams — non-blocking. Call from GUI or CLI.
    public func start() {
        var created = 0
        for w in watchers where w.enabled {
            let expanded = (w.path as NSString).expandingTildeInPath
            let rootPath = URL(filePath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
            guard FileManager.default.fileExists(atPath: rootPath) else {
                Logger.warn("Watch path does not exist: \(expanded)"); continue
            }
            Logger.info("Watching: \(rootPath)\(w.recursive ? " (recursive)" : "")")
            guard let stream = makeStream(rootPath: rootPath, watcher: w) else {
                Logger.error("Failed to create FSEvent stream for: \(rootPath)"); continue
            }
            stateLock.withLock { streams.append(stream) }
            created += 1
        }
        Logger.info("Doumi running — \(created) folder(s) active")
    }

    /// Start and block forever — for CLI use.
    public func startBlocking() { start(); dispatchMain() }

    public func stop() {
        let toStop = stateLock.withLock { () -> [FSEventStreamRef] in
            defer { streams.removeAll(); lastSeen.removeAll() }
            return streams
        }
        for s in toStop { FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s) }
    }

    fileprivate func handleEvent(path: String, watcher: WatcherConfig) {
        let shouldProcess = stateLock.withLock { () -> Bool in
            let now = Date()
            if lastSeen.count > 1000 { lastSeen = lastSeen.filter { now.timeIntervalSince($0.value) <= 60 } }
            if let last = lastSeen[path], now.timeIntervalSince(last) < debounceInterval { return false }
            lastSeen[path] = now
            return true
        }
        guard shouldProcess else { return }
        let url = URL(filePath: path)
        Logger.debug("Event: \(url.lastPathComponent)")
        engine.handle(url: url, watcher: watcher)
    }

    private func makeStream(rootPath: String, watcher: WatcherConfig) -> FSEventStreamRef? {
        let box = CallbackBox(watcher: self, config: watcher, rootPath: rootPath)
        var ctx = FSEventStreamContext(
            version: 0, info: Unmanaged.passRetained(box).toOpaque(), retain: nil,
            release: { ptr in if let p = ptr { Unmanaged<CallbackBox>.fromOpaque(p).release() } },
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer
        )
        let cb: FSEventStreamCallback = { _, info, numEvents, eventPaths, eventFlags, _ in
            guard let info else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(info).takeUnretainedValue()
            let pathArray = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as NSArray
            let flagBuf = UnsafeBufferPointer(start: eventFlags, count: numEvents)
            let itemMask = UInt32(kFSEventStreamEventFlagItemIsFile | kFSEventStreamEventFlagItemIsDir | kFSEventStreamEventFlagItemIsSymlink)
            let changeMask = UInt32(kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemModified | kFSEventStreamEventFlagItemRenamed)

            for i in 0..<numEvents {
                guard let path = pathArray[i] as? String else { continue }
                let eventURL = URL(filePath: path).standardizedFileURL
                let eventPath = eventURL.path
                if eventPath == box.rootPath { continue }

                if !box.config.recursive {
                    let parent = eventURL.deletingLastPathComponent().standardizedFileURL
                    if parent.path != box.rootPath && parent.resolvingSymlinksInPath().standardizedFileURL.path != box.rootPath {
                        continue
                    }
                }
                let f = flagBuf[i]
                guard (f & itemMask) != 0 && (f & changeMask) != 0 else { continue }
                box.watcher.handleEvent(path: eventPath, watcher: box.config)
            }
        }
        guard let stream = FSEventStreamCreate(
            nil, cb, &ctx, [rootPath] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), debounceInterval, flags
        ) else { return nil }
        FSEventStreamSetDispatchQueue(stream, DispatchQueue.global(qos: .utility))
        FSEventStreamStart(stream)
        return stream
    }
}

private final class CallbackBox: Sendable {
    let watcher: DirectoryWatcher
    let config: WatcherConfig
    let rootPath: String
    init(watcher: DirectoryWatcher, config: WatcherConfig, rootPath: String) {
        self.watcher = watcher; self.config = config; self.rootPath = rootPath
    }
}
