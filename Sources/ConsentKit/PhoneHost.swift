#if canImport(UIKit)
import ConsentKitCore
import Foundation

/// What the phone gives the engine: one stored text, two requests, the clock and its languages.
final class PhoneHost: NSObject, EngineHost, URLSessionTaskDelegate {
    /// The starting file the developer adds to the app.
    static let startingFileName = "consent-start"
    private static let answerMax = 1 << 20

    private let base: String
    private let folder: URL
    private let bundle: Bundle
    private var session: URLSession!

    /// Where the kit keeps its one file: the app's support folder, in a folder of its own.
    static var standardFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory,
                                               in: .userDomainMask)[0]
        return support.appendingPathComponent("com.documarium.consentkit", isDirectory: true)
    }

    private var stateFile: URL { folder.appendingPathComponent("state.json") }

    init(base: String, folder: URL, bundle: Bundle) {
        self.base = base
        self.folder = folder
        self.bundle = bundle
        super.init()
        // No cookies, no cache: nothing about a request is kept by the phone.
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.httpCookieStorage = nil
        config.urlCache = nil
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    func load() -> String? { try? String(contentsOf: stateFile, encoding: .utf8) }

    /// The whole folder is left out of backups: a new phone asks again, and the consent ID does
    /// not travel. Marked on the folder, because a file written anew loses its own mark.
    func save(_ state: String) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var marked = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try marked.setResourceValues(values)
            try Data(state.utf8).write(to: stateFile, options: .atomic)
        } catch {
            log("The choice could not be saved: \(error.localizedDescription)")
        }
    }

    var startingFile: String? {
        guard let url = bundle.url(forResource: PhoneHost.startingFileName, withExtension: "json")
        else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    func get(_ path: String, _ response: @escaping (Int, String?) -> Void) {
        send(path, nil, response)
    }

    func post(_ path: String, _ json: String, _ response: @escaping (Int) -> Void) {
        send(path, json) { status, _ in response(status) }
    }

    private func send(_ path: String, _ json: String?,
                      _ response: @escaping (Int, String?) -> Void) {
        guard let url = URL(string: base + path) else {
            DispatchQueue.main.async { response(0, nil) }
            return
        }
        var request = URLRequest(url: url)
        // The phone's own would name the app and the system version.
        request.setValue("ConsentKit/\(ConsentKit.version)", forHTTPHeaderField: "User-Agent")
        if let json = json {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(json.utf8)
        }
        session.dataTask(with: request) { data, reply, _ in
            var status = (reply as? HTTPURLResponse)?.statusCode ?? 0
            var body: String?
            if status == 200, let data = data, data.count <= PhoneHost.answerMax {
                body = String(data: data, encoding: .utf8)
            } else if status == 200 && json == nil {
                status = 0
            }
            DispatchQueue.main.async { response(status, body) }
        }.resume()
    }

    /// Our address never moves a request, so a move is not followed.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func after(_ millis: Int64, _ run: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(millis)), execute: run)
    }

    func newId() -> String { UUID().uuidString.lowercased() }

    var languages: [String] { Locale.preferredLanguages }

    var trialCopy: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    var appVersion: String? {
        bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    func log(_ message: String) { NSLog("ConsentKit: %@", message) }
}
#endif
