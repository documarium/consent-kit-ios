import Foundation
import Network

/// Our address, played by the test: one answer for every ask, and every record taken.
final class Server {
    private let listener: NWListener
    private let answer: Data

    /// The address to give the app, once `start` has returned.
    private(set) var address = ""

    init(answer: Data) throws {
        self.answer = answer
        listener = try NWListener(using: .tcp, on: .any)
    }

    func start() {
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global())
            self?.read(connection, Data())
        }
        listener.start(queue: .global())
        _ = ready.wait(timeout: .now() + 10)
        address = "http://127.0.0.1:\(listener.port?.rawValue ?? 0)"
    }

    func stop() {
        listener.cancel()
    }

    private func read(_ connection: NWConnection, _ sofar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) {
            [weak self] data, _, complete, error in
            var all = sofar
            if let data = data { all.append(data) }
            if all.range(of: Data("\r\n\r\n".utf8)) != nil {
                self?.answer(connection, all)
            } else if complete || error != nil {
                connection.cancel()
            } else {
                self?.read(connection, all)
            }
        }
    }

    private func answer(_ connection: NWConnection, _ request: Data) {
        let ask = request.starts(with: Data("GET /k/".utf8))
        let body = ask ? answer : Data()
        let status = ask ? "200 OK" : "204 No Content"
        var out = Data(("HTTP/1.1 \(status)\r\nContent-Type: application/json\r\n"
            + "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n").utf8)
        out.append(body)
        connection.send(content: out, completion: .contentProcessed { _ in connection.cancel() })
    }
}
