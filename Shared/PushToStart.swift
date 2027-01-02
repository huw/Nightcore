import ActivityKit
import Foundation

/// Starts the break's Live Activity through Apple's push service, for when iOS won't let a shield start one.
/// The service is in `worker/`. Builds made before it is set up have no address for it.
enum PushToStart {
    private static let tokenKey = "pushToStartToken"

    /// Saved by the app, for the shield to use.
    static var token: String? {
        get { AppGroup.defaults.string(forKey: tokenKey) }
        set { AppGroup.defaults.set(newValue, forKey: tokenKey) }
    }

    static var serviceURL: URL? {
        guard
            let text = Bundle.main.object(forInfoDictionaryKey: "PushServiceURL") as? String,
            let url = URL(string: text),
            url.scheme == "https"
        else {
            return nil
        }
        return url.appendingPathComponent("break")
    }

    /// Waits for the answer. True means Apple has accepted it, not that it has arrived.
    static func startBreak(from start: Date, to end: Date) -> Bool {
        guard let url = serviceURL, let token else {
            EventLog.write("push: not set up (\(serviceURL == nil ? "no service" : "no token"))")
            return false
        }
        var request = URLRequest(url: url, timeoutInterval: 4)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(
            Body(token: token, startedAt: start.timeIntervalSince1970, endsAt: end.timeIntervalSince1970)
        )

        let started = Date()
        let answer = Answer()
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let response = response as? HTTPURLResponse {
                let text = data.flatMap { String(data: $0.prefix(200), encoding: .utf8) } ?? ""
                answer.finish(status: response.statusCode, text: text)
            } else {
                answer.finish(status: nil, text: error.map { "\($0.localizedDescription)" } ?? "no answer")
            }
        }
        task.resume()
        let result = answer.wait(seconds: 4)
        if result.status == nil {
            task.cancel()
        }
        let took = String(format: "%.1f", Date().timeIntervalSince(started))
        EventLog.write("push: \(result.status.map(String.init) ?? "failed") \(result.text), took \(took) s")
        if result.status == 410 {
            // Apple has retired it. The app saves the next one.
            self.token = nil
        }
        return result.status == 200
    }

    private struct Body: Encodable {
        let token: String
        let startedAt: Double
        let endsAt: Double
    }

    /// Carries the result from URLSession's thread to the one waiting.
    private final class Answer: @unchecked Sendable {
        private let lock = NSLock()
        private let done = DispatchSemaphore(value: 0)
        private var result: (status: Int?, text: String) = (nil, "timed out")

        func finish(status: Int?, text: String) {
            lock.withLock { result = (status, text) }
            done.signal()
        }

        func wait(seconds: TimeInterval) -> (status: Int?, text: String) {
            _ = done.wait(timeout: .now() + seconds)
            return lock.withLock { result }
        }
    }
}
