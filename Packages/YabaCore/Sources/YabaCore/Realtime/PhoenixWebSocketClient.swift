import Foundation

public enum PhoenixRealtimeEvent: Sendable {
    case subscribed(topic: String)
    case postgresChange(table: String, type: String, record: [String: String])
    case captainMoved(lat: Double, lng: Double, updatedAt: String?)
    case disconnected
}

/// Phoenix Channels v1.0.0 WebSocket client matching Android `TripRealtimeClient.kt`.
public actor PhoenixWebSocketClient {
    private let config: YabaConfig
    private let authInterceptor: AuthInterceptor
    private let urlSession: URLSession
    private let heartbeatIntervalSeconds: TimeInterval = 25
    private let reconnectDelaysSeconds: [TimeInterval] = [1, 2, 5, 10, 20]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var refCounter: Int = 0
    private var joinRef: String?
    private var activeTopic: String?
    private var activeTripId: String?
    private var activeCaptainId: String?
    private var reconnectAttempt: Int = 0
    private var isStopped: Bool = true

    private var eventContinuation: AsyncStream<PhoenixRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
        self.urlSession = URLSession(configuration: .default)
    }

    public func watchTrip(tripId: String, captainId: String? = nil) -> AsyncStream<PhoenixRealtimeEvent> {
        stopInternal()
        isStopped = false
        activeTripId = tripId
        activeCaptainId = captainId
        activeTopic = "realtime:yabah-trip-\(tripId)"
        reconnectAttempt = 0

        let stream = AsyncStream<PhoenixRealtimeEvent> { continuation in
            self.eventContinuation = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.stop() }
            }
        }

        Task { await connect() }
        return stream
    }

    public func stop() {
        stopInternal()
        eventContinuation?.finish()
        eventContinuation = nil
    }

    private func stopInternal() {
        isStopped = true
        activeTopic = nil
        activeTripId = nil
        activeCaptainId = nil
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        socketTask?.cancel(with: .normalClosure, reason: nil)
        socketTask = nil
        joinRef = nil
    }

    private func connect() async {
        guard !isStopped,
              let topic = activeTopic,
              let tripId = activeTripId,
              let wsURL = config.realtimeWebSocketURL,
              let accessToken = await authInterceptor.validAccessToken() else {
            scheduleReconnect()
            return
        }

        let task = urlSession.webSocketTask(with: wsURL)
        socketTask = task
        task.resume()

        let ref = nextRef()
        joinRef = ref
        let joinFrame = buildJoinMessage(
            topic: topic,
            tripId: tripId,
            captainId: activeCaptainId,
            accessToken: accessToken,
            ref: ref
        )

        do {
            try await task.send(.string(joinFrame))
            startHeartbeat(on: task)
            startReceiving(on: task)
        } catch {
            handleDisconnect()
        }
    }

    private func startReceiving(on task: URLSessionWebSocketTask) {
        receiveTask?.cancel()
        receiveTask = Task {
            while !Task.isCancelled && !isStopped {
                do {
                    let message = try await task.receive()
                    switch message {
                    case .string(let text):
                        handleIncomingFrame(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            handleIncomingFrame(text)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    handleDisconnect()
                    break
                }
            }
        }
    }

    private func startHeartbeat(on task: URLSessionWebSocketTask) {
        heartbeatTask?.cancel()
        heartbeatTask = Task {
            while !Task.isCancelled && !isStopped {
                try? await Task.sleep(nanoseconds: UInt64(heartbeatIntervalSeconds * 1_000_000_000))
                guard !Task.isCancelled && !isStopped else { break }
                let ref = nextRef()
                let heartbeat = """
                {"topic":"phoenix","event":"heartbeat","payload":{},"ref":"\(ref)"}
                """
                do {
                    try await task.send(.string(heartbeat))
                } catch {
                    handleDisconnect()
                    break
                }
            }
        }
    }

    private func handleIncomingFrame(_ text: String) {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = json["event"] as? String,
              let payload = json["payload"] as? [String: Any] else {
            return
        }

        switch event {
        case "phx_reply":
            if (payload["status"] as? String) == "ok",
               let ref = json["ref"] as? String,
               ref == joinRef,
               let topic = activeTopic {
                reconnectAttempt = 0
                eventContinuation?.yield(.subscribed(topic: topic))
            }
        case "phx_error", "phx_close":
            handleDisconnect()
        case "postgres_changes":
            guard let inner = payload["data"] as? [String: Any],
                  let table = inner["table"] as? String,
                  let record = inner["record"] as? [String: Any] else {
                return
            }
            if table == "captain_presence",
               let lat = record["latitude"] as? Double,
               let lng = record["longitude"] as? Double {
                let updatedAt = record["location_updated_at"] as? String
                eventContinuation?.yield(.captainMoved(lat: lat, lng: lng, updatedAt: updatedAt))
                return
            }
            let changeType = (inner["type"] as? String) ?? "UPDATE"
            let stringified = record.reduce(into: [String: String]()) { partial, item in
                partial[item.key] = String(describing: item.value)
            }
            eventContinuation?.yield(.postgresChange(table: table, type: changeType, record: stringified))
        default:
            break
        }
    }

    private func handleDisconnect() {
        guard !isStopped else { return }
        heartbeatTask?.cancel()
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        eventContinuation?.yield(.disconnected)
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        guard !isStopped, reconnectTask == nil else { return }
        let index = min(reconnectAttempt, reconnectDelaysSeconds.count - 1)
        let delay = reconnectDelaysSeconds[index]
        reconnectAttempt += 1

        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            reconnectTask = nil
            await connect()
        }
    }

    private func nextRef() -> String {
        refCounter += 1
        return String(refCounter)
    }

    private func buildJoinMessage(
        topic: String,
        tripId: String,
        captainId: String?,
        accessToken: String,
        ref: String
    ) -> String {
        var changes: [[String: String]] = [
            ["event": "UPDATE", "schema": "public", "table": "trips", "filter": "id=eq.\(tripId)"],
            ["event": "INSERT", "schema": "public", "table": "trip_events", "filter": "trip_id=eq.\(tripId)"],
            ["event": "*", "schema": "public", "table": "trip_destination_changes", "filter": "trip_id=eq.\(tripId)"]
        ]
        if let captainId, !captainId.isEmpty {
            changes.append([
                "event": "*",
                "schema": "public",
                "table": "captain_presence",
                "filter": "captain_id=eq.\(captainId)"
            ])
        }

        let envelope: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": [
                "config": [
                    "broadcast": ["ack": false, "self": false],
                    "presence": ["key": ""],
                    "postgres_changes": changes,
                    "private": false
                ],
                "access_token": accessToken
            ],
            "ref": ref
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: envelope),
              let jsonString = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return jsonString
    }
}
