import Foundation

public enum PhoenixRealtimeEvent: Sendable {
    case subscribed(topic: String)
    case postgresChange(table: String, type: String, record: [String: String])
    case captainMoved(lat: Double, lng: Double, updatedAt: String?)
    case disconnected
}

public enum TripChatRealtimeEvent: Sendable {
    case subscribed(topic: String)
    case messageRow(id: String, senderId: String, body: String, createdAt: String, readAt: String?, clientMessageId: String?)
    case messagePing(senderId: String?, clientMessageId: String?)
    case readReceipt(readerId: String?)
    case disconnected
}

public enum MaintenanceRealtimeEvent: Sendable {
    case subscribed
    case maintenanceChanged
    case disconnected
}

public enum FamilyTrackingRealtimeEvent: Sendable {
    case subscribed(sessionId: String)
    case locationUpdated(lat: Double, lng: Double, bearing: Double?, speedMps: Double?, etaMinutes: Int?, distanceRemainingM: Double?, stage: FamilyTrackingStage?)
    case statusUpdated(stage: FamilyTrackingStage, ended: Bool)
    case recipientJoined(sessionId: String)
    case shareEnded(reason: String?)
    case disconnected(terminal: Bool, reason: String?)
}

private func coerceDouble(_ value: Any?) -> Double? {
    if let d = value as? Double, d.isFinite { return d }
    if let i = value as? Int { return Double(i) }
    if let n = value as? NSNumber { return n.doubleValue }
    if let s = value as? String { return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
    return nil
}

private func stringifyRecord(_ record: [String: Any]) -> [String: String] {
    record.reduce(into: [String: String]()) { partial, item in
        if item.value is NSNull { return }
        if let s = item.value as? String {
            partial[item.key] = s
        } else if let b = item.value as? Bool {
            partial[item.key] = b ? "true" : "false"
        } else if let n = item.value as? NSNumber {
            partial[item.key] = n.stringValue
        } else {
            partial[item.key] = String(describing: item.value)
        }
    }
}

/// Phoenix Channels v1.0.0 WebSocket client matching Android `TripRealtimeClient.kt`.
public actor PhoenixWebSocketClient {
    private let config: YabaConfig
    private let authInterceptor: AuthInterceptor
    private let urlSession: URLSession
    private let heartbeatIntervalSeconds: TimeInterval = 25
    private let maxUnansweredHeartbeats = 2
    private let reconnectDelaysSeconds: [TimeInterval] = [1, 2, 5, 10, 20]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var refCounter: Int = 0
    private var joinRef: String?
    private var pendingHeartbeatRefs: Set<String> = []
    private var unansweredHeartbeats: Int = 0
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
        if !isStopped && activeTripId == tripId && activeCaptainId == captainId, let existing = eventContinuation {
            let stream = AsyncStream<PhoenixRealtimeEvent> { continuation in
                existing.finish()
                self.eventContinuation = continuation
                continuation.onTermination = { [weak self] _ in
                    Task { await self?.stop() }
                }
            }
            return stream
        }

        stopInternal()
        eventContinuation?.finish()
        eventContinuation = nil

        isStopped = false
        activeTripId = tripId
        activeCaptainId = captainId
        activeTopic = "realtime:yabah-trip-\(tripId)"
        reconnectAttempt = 0
        unansweredHeartbeats = 0
        pendingHeartbeatRefs.removeAll()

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
        pendingHeartbeatRefs.removeAll()
        unansweredHeartbeats = 0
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

        pendingHeartbeatRefs.removeAll()
        unansweredHeartbeats = 0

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
                if !pendingHeartbeatRefs.isEmpty {
                    unansweredHeartbeats += 1
                    if unansweredHeartbeats >= maxUnansweredHeartbeats {
                        handleDisconnect()
                        break
                    }
                }
                let ref = nextRef()
                pendingHeartbeatRefs.insert(ref)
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
            let ref = json["ref"] as? String
            if let ref, pendingHeartbeatRefs.remove(ref) != nil {
                unansweredHeartbeats = 0
                return
            }
            let status = (payload["status"] as? String)?.lowercased()
            if status == "ok", ref == joinRef, let topic = activeTopic {
                reconnectAttempt = 0
                eventContinuation?.yield(.subscribed(topic: topic))
            } else if status == "error" {
                handleDisconnect()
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
               let lat = coerceDouble(record["latitude"]),
               let lng = coerceDouble(record["longitude"]) {
                let updatedAt = record["location_updated_at"] as? String
                eventContinuation?.yield(.captainMoved(lat: lat, lng: lng, updatedAt: updatedAt))
                return
            }
            let changeType = (inner["type"] as? String) ?? "UPDATE"
            eventContinuation?.yield(.postgresChange(table: table, type: changeType, record: stringifyRecord(record)))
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

/// Phoenix Channels client matching Android `TripChatRealtimeClient.kt` (`realtime:yabah-trip-chat:<tripId>`).
public actor TripChatRealtimeClient {
    private let config: YabaConfig
    private let authInterceptor: AuthInterceptor
    private let urlSession = URLSession(configuration: .default)
    private let reconnectDelaysSeconds: [TimeInterval] = [1, 2, 5, 10, 20]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var refCounter = 0
    private var joinRef: String?
    private var activeTopic: String?
    private var activeTripId: String?
    private var isStopped = true
    private var reconnectAttempt = 0
    private var continuation: AsyncStream<TripChatRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
    }

    public func watchChat(tripId: String) -> AsyncStream<TripChatRealtimeEvent> {
        stop()
        isStopped = false
        activeTripId = tripId
        activeTopic = "realtime:yabah-trip-chat:\(tripId)"
        reconnectAttempt = 0

        let stream = AsyncStream<TripChatRealtimeEvent> { cont in
            self.continuation = cont
            cont.onTermination = { [weak self] _ in
                Task { await self?.stop() }
            }
        }
        Task { await connect() }
        return stream
    }

    public func sendBroadcast(event: String, payload: [String: String]) async {
        guard let socketTask, let activeTopic else { return }
        refCounter += 1
        let envelope: [String: Any] = [
            "topic": activeTopic,
            "event": "broadcast",
            "payload": [
                "type": "broadcast",
                "event": event,
                "payload": payload
            ],
            "ref": String(refCounter)
        ]
        if let data = try? JSONSerialization.data(withJSONObject: envelope),
           let str = String(data: data, encoding: .utf8) {
            try? await socketTask.send(.string(str))
        }
    }

    public func stop() {
        isStopped = true
        activeTopic = nil
        activeTripId = nil
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        socketTask?.cancel(with: .normalClosure, reason: nil)
        socketTask = nil
        joinRef = nil
        continuation?.finish()
        continuation = nil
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

        refCounter += 1
        let ref = String(refCounter)
        joinRef = ref

        let envelope: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": [
                "config": [
                    "broadcast": ["ack": false, "self": false],
                    "presence": ["key": ""],
                    "postgres_changes": [
                        ["event": "INSERT", "schema": "public", "table": "trip_messages", "filter": "trip_id=eq.\(tripId)"],
                        ["event": "UPDATE", "schema": "public", "table": "trip_messages", "filter": "trip_id=eq.\(tripId)"]
                    ],
                    "private": true
                ],
                "access_token": accessToken
            ],
            "ref": ref
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: envelope),
              let joinJson = String(data: data, encoding: .utf8) else {
            return
        }

        do {
            try await task.send(.string(joinJson))
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped else { break }
                    self.refCounter += 1
                    try? await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(self.refCounter)\"}"))
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped {
                    do {
                        let msg = try await task.receive()
                        if case .string(let text) = msg {
                            handleFrame(text)
                        }
                    } catch {
                        handleDisconnect()
                        break
                    }
                }
            }
        } catch {
            handleDisconnect()
        }
    }

    private func handleFrame(_ text: String) {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = json["event"] as? String,
              let payload = json["payload"] as? [String: Any] else {
            return
        }
        switch event {
        case "phx_reply":
            if (payload["status"] as? String) == "ok",
               (json["ref"] as? String) == joinRef,
               let activeTopic {
                reconnectAttempt = 0
                continuation?.yield(.subscribed(topic: activeTopic))
            } else if (payload["status"] as? String) == "error" {
                handleDisconnect()
            }
        case "postgres_changes":
            guard let inner = payload["data"] as? [String: Any],
                  (inner["table"] as? String) == "trip_messages",
                  let record = inner["record"] as? [String: Any],
                  let id = record["id"] as? String,
                  let senderId = record["sender_id"] as? String,
                  let body = record["body"] as? String else {
                return
            }
            continuation?.yield(.messageRow(
                id: id,
                senderId: senderId,
                body: body,
                createdAt: (record["created_at"] as? String) ?? "",
                readAt: record["read_at"] as? String,
                clientMessageId: record["client_message_id"] as? String
            ))
        case "broadcast":
            let bEvent = payload["event"] as? String
            let inner = payload["payload"] as? [String: Any]
            if bEvent == "trip_message_ping" {
                continuation?.yield(.messagePing(
                    senderId: inner?["sender_id"] as? String,
                    clientMessageId: inner?["client_message_id"] as? String
                ))
            } else if bEvent == "trip_read_receipt" {
                continuation?.yield(.readReceipt(readerId: inner?["reader_id"] as? String))
            }
        case "phx_error", "phx_close":
            handleDisconnect()
        default:
            break
        }
    }

    private func handleDisconnect() {
        guard !isStopped else { return }
        heartbeatTask?.cancel()
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        continuation?.yield(.disconnected)
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        guard !isStopped, reconnectTask == nil else { return }
        let idx = min(reconnectAttempt, reconnectDelaysSeconds.count - 1)
        let delay = reconnectDelaysSeconds[idx]
        reconnectAttempt += 1
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            reconnectTask = nil
            await connect()
        }
    }
}

/// Read-only Phoenix Channels client for live Family Trip Share (`FamilyTrackingRealtimeClient.kt` parity).
public actor FamilyTrackingRealtimeClient {
    private let config: YabaConfig
    private let authInterceptor: AuthInterceptor
    private let urlSession = URLSession(configuration: .default)
    private let reconnectDelaysSeconds: [TimeInterval] = [1, 2, 4, 8, 15]
    private static let terminalReasons: Set<String> = [
        "UNAUTHORIZED_TOPIC", "RECIPIENT_REVOKED", "OWNER_STOPPED",
        "TRIP_COMPLETED", "TRIP_CANCELLED", "FAMILY_SHARE_ENDED"
    ]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var sessionId: String?
    private var refCounter = 0
    private var isStopped = true
    private var reconnectAttempt = 0
    private var unansweredHeartbeats = 0
    private var continuation: AsyncStream<FamilyTrackingRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
    }

    public func watchSession(sessionId: String) -> AsyncStream<FamilyTrackingRealtimeEvent> {
        stopInternal()
        self.sessionId = sessionId
        self.isStopped = false
        self.reconnectAttempt = 0

        return AsyncStream { continuation in
            self.continuation = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.stop() }
            }
            Task { await self.connect() }
        }
    }

    public func stop() {
        stopInternal()
        continuation?.finish()
        continuation = nil
    }

    private func stopInternal() {
        isStopped = true
        heartbeatTask?.cancel(); heartbeatTask = nil
        receiveTask?.cancel(); receiveTask = nil
        reconnectTask?.cancel(); reconnectTask = nil
        socketTask?.cancel(with: .goingAway, reason: nil); socketTask = nil
        unansweredHeartbeats = 0
    }

    private func connect() async {
        guard !isStopped,
              let sessionId,
              let wsURL = config.realtimeWebSocketURL else { return }
        let token = await authInterceptor.validAccessToken()
        let task = urlSession.webSocketTask(with: wsURL)
        self.socketTask = task
        task.resume()

        refCounter += 1
        let joinRef = "\(refCounter)"
        let topic = "realtime:yabah-family-share:\(sessionId)"
        var payload: [String: Any] = [
            "config": [
                "broadcast": ["ack": false, "self": false],
                "presence": ["key": ""],
                "postgres_changes": [],
                "private": true
            ]
        ]
        if let token, !token.isEmpty {
            payload["access_token"] = token
        }
        let envelope: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": payload,
            "ref": joinRef
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: envelope),
              let joinJson = String(data: data, encoding: .utf8) else { return }

        do {
            try await task.send(.string(joinJson))
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped else { break }
                    if unansweredHeartbeats >= 2 {
                        handleDisconnect(terminal: false, reason: "heartbeat_timeout")
                        break
                    }
                    unansweredHeartbeats += 1
                    self.refCounter += 1
                    try? await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(self.refCounter)\"}"))
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped {
                    do {
                        let msg = try await task.receive()
                        if case .string(let text) = msg,
                           let d = text.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let ev = json["event"] as? String {
                            let top = json["topic"] as? String ?? ""
                            let pay = json["payload"] as? [String: Any] ?? [:]

                            if ev == "phx_reply" && top == "phoenix" {
                                unansweredHeartbeats = 0
                            } else if ev == "phx_reply" && top == topic {
                                let status = (pay["status"] as? String)?.lowercased()
                                let reason = ((pay["response"] as? [String: Any])?["reason"] as? String)?.uppercased()
                                if status == "ok" {
                                    reconnectAttempt = 0
                                    continuation?.yield(.subscribed(sessionId: sessionId))
                                } else if let reason, Self.terminalReasons.contains(reason) {
                                    handleDisconnect(terminal: true, reason: reason)
                                    break
                                } else {
                                    handleDisconnect(terminal: false, reason: reason)
                                    break
                                }
                            } else if ev == "broadcast" {
                                let innerEvent = (pay["event"] as? String)?.lowercased() ?? ""
                                let innerPayload = (pay["payload"] as? [String: Any]) ?? pay
                                handleBroadcast(event: innerEvent, payload: innerPayload)
                            } else if ev == "phx_close" || ev == "phx_error" {
                                let reason = (pay["reason"] as? String)?.uppercased()
                                let isTerm = reason.map { Self.terminalReasons.contains($0) } ?? false
                                handleDisconnect(terminal: isTerm, reason: reason)
                                break
                            }
                        }
                    } catch {
                        handleDisconnect(terminal: false, reason: nil)
                        break
                    }
                }
            }
        } catch {
            handleDisconnect(terminal: false, reason: nil)
        }
    }

    private func handleBroadcast(event: String, payload: [String: Any]) {
        switch event {
        case "family_loc":
            guard let lat = coerceDouble(payload["lat"]),
                  let lng = coerceDouble(payload["lng"]) else { return }
            let bearing = coerceDouble(payload["bearing"])
            let speed = coerceDouble(payload["speed_mps"])
            let eta = coerceDouble(payload["eta_minutes"]).map(Int.init)
            let dist = coerceDouble(payload["distance_remaining_m"])
            let stageRaw = (payload["stage_code"] as? String ?? payload["trip_status"] as? String)?.lowercased()
            let stage = stageRaw.flatMap(FamilyTrackingStage.init(rawValue:))
            continuation?.yield(.locationUpdated(
                lat: lat,
                lng: lng,
                bearing: bearing,
                speedMps: speed,
                etaMinutes: eta,
                distanceRemainingM: dist,
                stage: stage
            ))
        case "family_trip_status":
            let stageRaw = (payload["stage_code"] as? String ?? payload["trip_status"] as? String ?? "").lowercased()
            let stage = FamilyTrackingStage(rawValue: stageRaw) ?? .inProgress
            let ended = (payload["ended"] as? Bool) ?? false
            continuation?.yield(.statusUpdated(stage: stage, ended: ended))
        case "family_recipient_joined":
            continuation?.yield(.recipientJoined(sessionId: payload["session_id"] as? String ?? (sessionId ?? "")))
        case "family_share_ended":
            let reason = payload["reason"] as? String
            continuation?.yield(.shareEnded(reason: reason))
            stopInternal()
        default:
            break
        }
    }

    private func handleDisconnect(terminal: Bool, reason: String?) {
        guard !isStopped else { return }
        heartbeatTask?.cancel()
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        continuation?.yield(.disconnected(terminal: terminal, reason: reason))
        if terminal {
            stopInternal()
            return
        }
        guard reconnectTask == nil else { return }
        let idx = min(reconnectAttempt, reconnectDelaysSeconds.count - 1)
        let delay = reconnectDelaysSeconds[idx]
        reconnectAttempt += 1
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            reconnectTask = nil
            await connect()
        }
    }
}

/// Phoenix Channels client matching Android `AppMaintenanceRealtimeClient.kt`.
public actor AppMaintenanceRealtimeClient {
    private let config: YabaConfig
    private let urlSession = URLSession(configuration: .default)
    private let reconnectDelaysSeconds: [TimeInterval] = [1.5, 4, 10, 25]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var refCounter = 0
    private var isStopped = true
    private var reconnectAttempt = 0
    private var continuation: AsyncStream<MaintenanceRealtimeEvent>.Continuation?

    public init(config: YabaConfig) {
        self.config = config
    }

    public func watchMaintenance() -> AsyncStream<MaintenanceRealtimeEvent> {
        stop()
        isStopped = false
        reconnectAttempt = 0
        let stream = AsyncStream<MaintenanceRealtimeEvent> { cont in
            self.continuation = cont
            cont.onTermination = { [weak self] _ in
                Task { await self?.stop() }
            }
        }
        Task { await connect() }
        return stream
    }

    public func stop() {
        isStopped = true
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        socketTask?.cancel(with: .normalClosure, reason: nil)
        socketTask = nil
        continuation?.finish()
        continuation = nil
    }

    private func connect() async {
        guard !isStopped, let wsURL = config.realtimeWebSocketURL else { return }
        let topic = "realtime:yabah-maintenance-\(config.appTarget.rawValue)"
        let task = urlSession.webSocketTask(with: wsURL)
        socketTask = task
        task.resume()

        refCounter += 1
        let envelope: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": [
                "config": [
                    "broadcast": ["ack": false, "self": false],
                    "presence": ["key": ""],
                    "postgres_changes": [
                        ["event": "*", "schema": "public", "table": "app_maintenance_state", "filter": "app_type=eq.\(config.appTarget.rawValue)"]
                    ],
                    "private": false
                ],
                "access_token": config.publishableKey
            ],
            "ref": String(refCounter)
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: envelope),
              let joinJson = String(data: data, encoding: .utf8) else {
            return
        }

        do {
            try await task.send(.string(joinJson))
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped else { break }
                    self.refCounter += 1
                    try? await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(self.refCounter)\"}"))
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped {
                    do {
                        let msg = try await task.receive()
                        if case .string(let text) = msg,
                           let d = text.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let ev = json["event"] as? String {
                            if ev == "postgres_changes" {
                                continuation?.yield(.maintenanceChanged)
                            } else if ev == "phx_reply" {
                                reconnectAttempt = 0
                                continuation?.yield(.subscribed)
                            } else if ev == "phx_error" || ev == "phx_close" {
                                handleDisconnect()
                                break
                            }
                        }
                    } catch {
                        handleDisconnect()
                        break
                    }
                }
            }
        } catch {
            handleDisconnect()
        }
    }

    private func handleDisconnect() {
        guard !isStopped else { return }
        heartbeatTask?.cancel()
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        continuation?.yield(.disconnected)
        guard reconnectTask == nil else { return }
        let idx = min(reconnectAttempt, reconnectDelaysSeconds.count - 1)
        let delay = reconnectDelaysSeconds[idx]
        reconnectAttempt += 1
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            reconnectTask = nil
            await connect()
        }
    }
}

/// Read-only Phoenix Channels client for live Family Trip Share (`FamilyTrackingRealtimeClient.kt` parity).
public actor FamilyTrackingRealtimeClient {
    private let config: YabaConfig
    private let authInterceptor: AuthInterceptor
    private let urlSession = URLSession(configuration: .default)
    private let reconnectDelaysSeconds: [TimeInterval] = [1, 2, 4, 8, 15]
    private static let terminalReasons: Set<String> = [
        "UNAUTHORIZED_TOPIC", "RECIPIENT_REVOKED", "OWNER_STOPPED",
        "TRIP_COMPLETED", "TRIP_CANCELLED", "FAMILY_SHARE_ENDED"
    ]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var sessionId: String?
    private var refCounter = 0
    private var isStopped = true
    private var reconnectAttempt = 0
    private var unansweredHeartbeats = 0
    private var continuation: AsyncStream<FamilyTrackingRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
    }

    public func watchSession(sessionId: String) -> AsyncStream<FamilyTrackingRealtimeEvent> {
        stopInternal()
        self.sessionId = sessionId
        self.isStopped = false
        self.reconnectAttempt = 0

        return AsyncStream { continuation in
            self.continuation = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.stop() }
            }
            Task { await self.connect() }
        }
    }

    public func stop() {
        stopInternal()
        continuation?.finish()
        continuation = nil
    }

    private func stopInternal() {
        isStopped = true
        heartbeatTask?.cancel(); heartbeatTask = nil
        receiveTask?.cancel(); receiveTask = nil
        reconnectTask?.cancel(); reconnectTask = nil
        socketTask?.cancel(with: .goingAway, reason: nil); socketTask = nil
        unansweredHeartbeats = 0
    }

    private func connect() async {
        guard !isStopped,
              let sessionId,
              let wsURL = config.realtimeWebSocketURL else { return }
        let token = await authInterceptor.validAccessToken()
        let task = urlSession.webSocketTask(with: wsURL)
        self.socketTask = task
        task.resume()

        refCounter += 1
        let joinRef = "\(refCounter)"
        let topic = "realtime:yabah-family-share:\(sessionId)"
        var payload: [String: Any] = [
            "config": [
                "broadcast": ["ack": false, "self": false],
                "presence": ["key": ""],
                "postgres_changes": [],
                "private": true
            ]
        ]
        if let token, !token.isEmpty {
            payload["access_token"] = token
        }
        let envelope: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": payload,
            "ref": joinRef
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: envelope),
              let joinJson = String(data: data, encoding: .utf8) else { return }

        do {
            try await task.send(.string(joinJson))
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped else { break }
                    if unansweredHeartbeats >= 2 {
                        handleDisconnect(terminal: false, reason: "heartbeat_timeout")
                        break
                    }
                    unansweredHeartbeats += 1
                    self.refCounter += 1
                    try? await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(self.refCounter)\"}"))
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped {
                    do {
                        let msg = try await task.receive()
                        if case .string(let text) = msg,
                           let d = text.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let ev = json["event"] as? String {
                            let top = json["topic"] as? String ?? ""
                            let pay = json["payload"] as? [String: Any] ?? [:]

                            if ev == "phx_reply" && top == "phoenix" {
                                unansweredHeartbeats = 0
                            } else if ev == "phx_reply" && top == topic {
                                let status = (pay["status"] as? String)?.lowercased()
                                let reason = ((pay["response"] as? [String: Any])?["reason"] as? String)?.uppercased()
                                if status == "ok" {
                                    reconnectAttempt = 0
                                    continuation?.yield(.subscribed(sessionId: sessionId))
                                } else if let reason, Self.terminalReasons.contains(reason) {
                                    handleDisconnect(terminal: true, reason: reason)
                                    break
                                } else {
                                    handleDisconnect(terminal: false, reason: reason)
                                    break
                                }
                            } else if ev == "broadcast" {
                                let innerEvent = (pay["event"] as? String)?.lowercased() ?? ""
                                let innerPayload = (pay["payload"] as? [String: Any]) ?? pay
                                handleBroadcast(event: innerEvent, payload: innerPayload)
                            } else if ev == "phx_close" || ev == "phx_error" {
                                let reason = (pay["reason"] as? String)?.uppercased()
                                let isTerm = reason.map { Self.terminalReasons.contains($0) } ?? false
                                handleDisconnect(terminal: isTerm, reason: reason)
                                break
                            }
                        }
                    } catch {
                        handleDisconnect(terminal: false, reason: nil)
                        break
                    }
                }
            }
        } catch {
            handleDisconnect(terminal: false, reason: nil)
        }
    }

    private func handleBroadcast(event: String, payload: [String: Any]) {
        switch event {
        case "family_loc":
            guard let lat = coerceDouble(payload["lat"]),
                  let lng = coerceDouble(payload["lng"]) else { return }
            let bearing = coerceDouble(payload["bearing"])
            let speed = coerceDouble(payload["speed_mps"])
            let eta = coerceDouble(payload["eta_minutes"]).map(Int.init)
            let dist = coerceDouble(payload["distance_remaining_m"])
            let stageRaw = (payload["stage_code"] as? String ?? payload["trip_status"] as? String)?.lowercased()
            let stage = stageRaw.flatMap(FamilyTrackingStage.init(rawValue:))
            continuation?.yield(.locationUpdated(
                lat: lat,
                lng: lng,
                bearing: bearing,
                speedMps: speed,
                etaMinutes: eta,
                distanceRemainingM: dist,
                stage: stage
            ))
        case "family_trip_status":
            let stageRaw = (payload["stage_code"] as? String ?? payload["trip_status"] as? String ?? "").lowercased()
            let stage = FamilyTrackingStage(rawValue: stageRaw) ?? .inProgress
            let ended = (payload["ended"] as? Bool) ?? false
            continuation?.yield(.statusUpdated(stage: stage, ended: ended))
        case "family_recipient_joined":
            continuation?.yield(.recipientJoined(sessionId: payload["session_id"] as? String ?? (sessionId ?? "")))
        case "family_share_ended":
            let reason = payload["reason"] as? String
            continuation?.yield(.shareEnded(reason: reason))
            stopInternal()
        default:
            break
        }
    }

    private func handleDisconnect(terminal: Bool, reason: String?) {
        guard !isStopped else { return }
        heartbeatTask?.cancel()
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        continuation?.yield(.disconnected(terminal: terminal, reason: reason))
        if terminal {
            stopInternal()
            return
        }
        guard reconnectTask == nil else { return }
        let idx = min(reconnectAttempt, reconnectDelaysSeconds.count - 1)
        let delay = reconnectDelaysSeconds[idx]
        reconnectAttempt += 1
        reconnectTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            reconnectTask = nil
            await connect()
        }
    }
}
