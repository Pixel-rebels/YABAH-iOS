import Foundation

public enum PhoenixRealtimeEvent: Sendable {
    case subscribed(topic: String)
    case postgresChange(table: String, type: String, record: [String: String])
    case captainMoved(lat: Double, lng: Double, updatedAt: String?)
    case forceLogout(reasonAr: String?)
    case disconnected
    case rideOffer(tripId: String, pickupLat: Double, pickupLng: Double, pickupAddress: String?, dropoffAddress: String?, vehicleClass: String, fareIqd: Int?, distanceM: Int, vipLevel: Int, expiresInSec: Int)
    case rideTaken(tripId: String, takenBy: String)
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

/// Detects Phoenix/Realtime join rejections caused by auth/permission failures (`phx_reply` with `status == "error"`).
private func isPhoenixAuthRejection(_ payload: [String: Any]) -> Bool {
    var reason = ""
    if let response = payload["response"] as? [String: Any] {
        reason = (response["reason"] as? String) ?? (response["message"] as? String) ?? ""
    } else if let response = payload["response"] as? String {
        reason = response
    }
    let lowered = reason.lowercased()
    guard !lowered.isEmpty else { return false }
    let markers = ["unauthorized", "forbidden", "denied", "invalid token", "invalid_token", "jwt", "expired", "permission", "not allowed", "unauthenticated"]
    return markers.contains { lowered.contains($0) }
}

private let maxPhoenixAuthRejections = 2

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
    private let reconnectDelaysSeconds: [TimeInterval] = [1, 2, 4, 8, 16, 30]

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
    private var authRejectionCount: Int = 0
    private var isStopped: Bool = true
    private var streamGeneration: UInt64 = 0

    private var eventContinuation: AsyncStream<PhoenixRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
        self.urlSession = URLSession(configuration: .default)
    }

    public func watchTrip(tripId: String, captainId: String? = nil) -> AsyncStream<PhoenixRealtimeEvent> {
        if !isStopped && activeTripId == tripId && activeCaptainId == captainId, let existing = eventContinuation {
            streamGeneration &+= 1
            let gen = streamGeneration
            let stream = AsyncStream<PhoenixRealtimeEvent> { continuation in
                existing.finish()
                self.eventContinuation = continuation
                continuation.onTermination = { [weak self] _ in
                    Task { await self?.stopIfCurrent(generation: gen) }
                }
            }
            return stream
        }

        stopInternal()
        eventContinuation?.finish()
        eventContinuation = nil

        streamGeneration &+= 1
        let gen = streamGeneration
        isStopped = false
        activeTripId = tripId
        activeCaptainId = captainId
        activeTopic = "realtime:yabah-trip-\(tripId)"
        reconnectAttempt = 0
        authRejectionCount = 0
        unansweredHeartbeats = 0
        pendingHeartbeatRefs.removeAll()

        let stream = AsyncStream<PhoenixRealtimeEvent> { continuation in
            self.eventContinuation = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.stopIfCurrent(generation: gen) }
            }
        }

        Task { await connect() }
        return stream
    }

    private func stopIfCurrent(generation: UInt64) {
        guard generation == streamGeneration else { return }
        stop()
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
              let wsURL = config.realtimeWebSocketURL else {
            return
        }
        let tripId = activeTripId ?? ""
        guard let accessToken = await authInterceptor.validAccessToken() else {
            guard !isStopped else { return }
            scheduleReconnect()
            return
        }
        guard !isStopped,
              activeTopic == topic else {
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
            guard !isStopped, socketTask === task else { return }
            startHeartbeat(on: task)
            startReceiving(on: task)
        } catch {
            handleDisconnect(for: task)
        }
    }

    private func startReceiving(on task: URLSessionWebSocketTask) {
        receiveTask?.cancel()
        receiveTask = Task {
            while !Task.isCancelled && !isStopped && socketTask === task {
                do {
                    let message = try await task.receive()
                    guard !isStopped && socketTask === task else { break }
                    switch message {
                    case .string(let text):
                        await handleIncomingFrame(text, from: task)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            await handleIncomingFrame(text, from: task)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    let closeCode = task.closeCode.rawValue
                    if closeCode == 4003 {
                        await triggerForceLogout(reasonAr: "تم حظر الحساب وإغلاق الجلسة الفوري (4003).", from: task)
                    } else {
                        handleDisconnect(for: task)
                    }
                    break
                }
            }
        }
    }

    private func startHeartbeat(on task: URLSessionWebSocketTask) {
        heartbeatTask?.cancel()
        heartbeatTask = Task {
            while !Task.isCancelled && !isStopped && socketTask === task {
                try? await Task.sleep(nanoseconds: UInt64(heartbeatIntervalSeconds * 1_000_000_000))
                guard !Task.isCancelled && !isStopped && socketTask === task else { break }
                if !pendingHeartbeatRefs.isEmpty {
                    unansweredHeartbeats += 1
                    if unansweredHeartbeats >= maxUnansweredHeartbeats {
                        handleDisconnect(for: task)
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
                    handleDisconnect(for: task)
                    break
                }
            }
        }
    }

    private func triggerForceLogout(reasonAr: String?, from task: URLSessionWebSocketTask) async {
        guard socketTask === task else { return }
        try? await authInterceptor.clearSession()
        eventContinuation?.yield(.forceLogout(reasonAr: reasonAr))
        await MainActor.run {
            NotificationCenter.default.post(
                name: .yabaAccountBannedForceLogout,
                object: nil,
                userInfo: ["reasonAr": reasonAr ?? "تم حظر الحساب من قبل الإدارة."]
            )
        }
        handleDisconnect(for: task, terminal: true)
    }

    private func handleIncomingFrame(_ text: String, from task: URLSessionWebSocketTask) async {
        guard socketTask === task, let data = text.data(using: .utf8) else { return }
        // Parse WebSocket JSON off the actor/Main thread to prevent UI stutters
        let parsed: (event: String, ref: String?, payload: [String: Any])? = await Task.detached(priority: .userInitiated) {
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let event = json["event"] as? String,
                  let payload = json["payload"] as? [String: Any] else {
                return nil
            }
            return (event, json["ref"] as? String, payload)
        }.value

        guard socketTask === task, let parsed else { return }
        let event = parsed.event
        let payload = parsed.payload

        switch event {
        case "force_logout":
            let reason = (payload["reason_ar"] as? String) ?? (payload["message_ar"] as? String)
            await triggerForceLogout(reasonAr: reason, from: task)
        case "phx_reply":
            let ref = parsed.ref
            if let ref, pendingHeartbeatRefs.remove(ref) != nil {
                unansweredHeartbeats = 0
                return
            }
            let status = (payload["status"] as? String)?.lowercased()
            if status == "ok", ref == joinRef, let topic = activeTopic {
                reconnectAttempt = 0
                authRejectionCount = 0
                eventContinuation?.yield(.subscribed(topic: topic))
            } else if status == "error" {
                authRejectionCount += 1
                let terminal = isPhoenixAuthRejection(payload) || authRejectionCount >= maxPhoenixAuthRejections
                handleDisconnect(for: task, terminal: terminal)
            }
        case "phx_error", "phx_close":
            if task.closeCode.rawValue == 4003 {
                await triggerForceLogout(reasonAr: nil, from: task)
            } else {
                handleDisconnect(for: task)
            }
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
        case "ride_offer":
            if let tripId = payload["trip_id"] as? String,
               let pickupLat = coerceDouble(payload["pickup_lat"]),
               let pickupLng = coerceDouble(payload["pickup_lng"]),
               let vehicleClass = payload["vehicle_class"] as? String {
                let pickupAddress = payload["pickup_address"] as? String
                let dropoffAddress = payload["dropoff_address"] as? String
                let fareIqd = (payload["fare_iqd"] as? NSNumber)?.intValue
                let distanceM = (payload["distance_m"] as? NSNumber)?.intValue ?? 0
                let vipLevel = (payload["vip_level"] as? NSNumber)?.intValue ?? 0
                let expiresInSec = (payload["expires_in_sec"] as? NSNumber)?.intValue ?? 0
                eventContinuation?.yield(.rideOffer(
                    tripId: tripId,
                    pickupLat: pickupLat,
                    pickupLng: pickupLng,
                    pickupAddress: pickupAddress,
                    dropoffAddress: dropoffAddress,
                    vehicleClass: vehicleClass,
                    fareIqd: fareIqd,
                    distanceM: distanceM,
                    vipLevel: vipLevel,
                    expiresInSec: expiresInSec
                ))
            }
        case "ride_taken":
            if let tripId = payload["trip_id"] as? String,
               let takenBy = payload["taken_by"] as? String {
                eventContinuation?.yield(.rideTaken(tripId: tripId, takenBy: takenBy))
            }
        default:
            break
        }
    }

    private func handleDisconnect(for task: URLSessionWebSocketTask, terminal: Bool = false) {
        guard !isStopped, socketTask === task else { return }
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        eventContinuation?.yield(.disconnected)
        if terminal {
            stopInternal()
            return
        }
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

    /// Subscribes to the captain broadcast topic (`captain:<cid>`) to receive real-time
    /// ride offers (`ride_offer`) and ride-taken notifications (`ride_taken`)
    /// published by `H3DispatchService`. This is separate from `watchTrip` which
    /// subscribes to `realtime:yabah-trip:<tripId>` for postgres_changes on a specific trip.
    public func watchCaptain(captainId: String) -> AsyncStream<PhoenixRealtimeEvent> {
        stopInternal()
        eventContinuation?.finish()
        eventContinuation = nil

        streamGeneration &+= 1
        let gen = streamGeneration
        isStopped = false
        activeTopic = "captain:\(captainId)"
        activeCaptainId = captainId
        activeTripId = nil
        reconnectAttempt = 0
        authRejectionCount = 0
        unansweredHeartbeats = 0
        pendingHeartbeatRefs.removeAll()

        let stream = AsyncStream<PhoenixRealtimeEvent> { continuation in
            self.eventContinuation = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.stopIfCurrent(generation: gen) }
            }
        }

        Task { await connect() }
        return stream
    }

    private func buildJoinMessage(
        topic: String,
        tripId: String,
        captainId: String?,
        accessToken: String,
        ref: String
    ) -> String {
        // For captain broadcast topics (e.g. captain:<cid>), tripId may be empty.
        // postgres_changes bindings are omitted; broadcast is still enabled.
        var changes: [[String: String]] = []
        if !tripId.isEmpty {
            changes = [
                ["event": "UPDATE", "schema": "public", "table": "trips", "filter": "id=eq.\(tripId)"],
                ["event": "INSERT", "schema": "public", "table": "trip_events", "filter": "trip_id=eq.\(tripId)"],
                ["event": "*", "schema": "public", "table": "trip_destination_changes", "filter": "trip_id=eq.\(tripId)"]
            ]
        }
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

    private let maxUnansweredHeartbeats = 2
    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var refCounter = 0
    private var joinRef: String?
    private var pendingHeartbeatRefs: Set<String> = []
    private var unansweredHeartbeats = 0
    private var activeTopic: String?
    private var activeTripId: String?
    private var isStopped = true
    private var reconnectAttempt = 0
    private var authRejectionCount = 0
    private var streamGeneration: UInt64 = 0
    private var continuation: AsyncStream<TripChatRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
    }

    public func watchChat(tripId: String) -> AsyncStream<TripChatRealtimeEvent> {
        stop()
        streamGeneration &+= 1
        let gen = streamGeneration
        isStopped = false
        activeTripId = tripId
        activeTopic = "realtime:yabah-trip-chat:\(tripId)"
        reconnectAttempt = 0

        let stream = AsyncStream<TripChatRealtimeEvent> { cont in
            self.continuation = cont
            cont.onTermination = { [weak self] _ in
                Task { await self?.stopIfCurrent(generation: gen) }
            }
        }
        Task { await connect() }
        return stream
    }

    private func stopIfCurrent(generation: UInt64) {
        guard generation == streamGeneration else { return }
        stop()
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
        pendingHeartbeatRefs.removeAll()
        unansweredHeartbeats = 0
        authRejectionCount = 0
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
              let wsURL = config.realtimeWebSocketURL else {
            return
        }
        let tripId = activeTripId ?? ""
        guard let accessToken = await authInterceptor.validAccessToken() else {
            guard !isStopped else { return }
            scheduleReconnect()
            return
        }
        guard !isStopped,
              activeTopic == topic else {
            return
        }

        pendingHeartbeatRefs.removeAll()
        unansweredHeartbeats = 0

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
            guard !isStopped, socketTask === task else { return }
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped && socketTask === task {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped && socketTask === task else { break }
                    if !pendingHeartbeatRefs.isEmpty {
                        unansweredHeartbeats += 1
                        if unansweredHeartbeats >= maxUnansweredHeartbeats {
                            handleDisconnect(for: task)
                            break
                        }
                    }
                    self.refCounter += 1
                    let hbRef = "\(self.refCounter)"
                    pendingHeartbeatRefs.insert(hbRef)
                    do {
                        try await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(hbRef)\"}"))
                    } catch {
                        handleDisconnect(for: task)
                        break
                    }
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped && socketTask === task {
                    do {
                        let msg = try await task.receive()
                        guard !isStopped && socketTask === task else { break }
                        if case .string(let text) = msg {
                            handleFrame(text, from: task)
                        }
                    } catch {
                        handleDisconnect(for: task)
                        break
                    }
                }
            }
        } catch {
            handleDisconnect(for: task)
        }
    }

    private func handleFrame(_ text: String, from task: URLSessionWebSocketTask) {
        guard socketTask === task,
              let data = text.data(using: .utf8),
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
            if status == "ok",
               ref == joinRef,
               let activeTopic {
                reconnectAttempt = 0
                authRejectionCount = 0
                continuation?.yield(.subscribed(topic: activeTopic))
            } else if status == "error" {
                authRejectionCount += 1
                let terminal = isPhoenixAuthRejection(payload) || authRejectionCount >= maxPhoenixAuthRejections
                handleDisconnect(for: task, terminal: terminal)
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
            handleDisconnect(for: task)
        default:
            break
        }
    }

    private func handleDisconnect(for task: URLSessionWebSocketTask, terminal: Bool = false) {
        guard !isStopped, socketTask === task else { return }
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        continuation?.yield(.disconnected)
        if terminal {
            isStopped = true
            activeTopic = nil
            activeTripId = nil
            reconnectTask?.cancel()
            reconnectTask = nil
            return
        }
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
    private var streamGeneration: UInt64 = 0
    private var continuation: AsyncStream<FamilyTrackingRealtimeEvent>.Continuation?

    public init(config: YabaConfig, authInterceptor: AuthInterceptor) {
        self.config = config
        self.authInterceptor = authInterceptor
    }

    public func watchSession(sessionId: String) -> AsyncStream<FamilyTrackingRealtimeEvent> {
        stopInternal()
        continuation?.finish()
        continuation = nil
        streamGeneration &+= 1
        let gen = streamGeneration
        self.sessionId = sessionId
        self.isStopped = false
        self.reconnectAttempt = 0

        return AsyncStream { continuation in
            self.continuation = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.stopIfCurrent(generation: gen) }
            }
            Task { await self.connect() }
        }
    }

    private func stopIfCurrent(generation: UInt64) {
        guard generation == streamGeneration else { return }
        stop()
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
        guard !isStopped, self.sessionId == sessionId else { return }
        unansweredHeartbeats = 0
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
            guard !isStopped, socketTask === task else { return }
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped && socketTask === task {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped && socketTask === task else { break }
                    if unansweredHeartbeats >= 2 {
                        handleDisconnect(terminal: false, reason: "heartbeat_timeout", for: task)
                        break
                    }
                    unansweredHeartbeats += 1
                    self.refCounter += 1
                    do {
                        try await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(self.refCounter)\"}"))
                    } catch {
                        handleDisconnect(terminal: false, reason: nil, for: task)
                        break
                    }
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped && socketTask === task {
                    do {
                        let msg = try await task.receive()
                        guard !isStopped && socketTask === task else { break }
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
                                    handleDisconnect(terminal: true, reason: reason, for: task)
                                    break
                                } else {
                                    handleDisconnect(terminal: false, reason: reason, for: task)
                                    break
                                }
                            } else if ev == "broadcast" {
                                let innerEvent = (pay["event"] as? String)?.lowercased() ?? ""
                                let innerPayload = (pay["payload"] as? [String: Any]) ?? pay
                                handleBroadcast(event: innerEvent, payload: innerPayload)
                            } else if ev == "phx_close" || ev == "phx_error" {
                                let reason = (pay["reason"] as? String)?.uppercased()
                                let isTerm = reason.map { Self.terminalReasons.contains($0) } ?? false
                                handleDisconnect(terminal: isTerm, reason: reason, for: task)
                                break
                            }
                        }
                    } catch {
                        handleDisconnect(terminal: false, reason: nil, for: task)
                        break
                    }
                }
            }
        } catch {
            handleDisconnect(terminal: false, reason: nil, for: task)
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

    private func handleDisconnect(terminal: Bool, reason: String?, for task: URLSessionWebSocketTask) {
        guard !isStopped, socketTask === task else { return }
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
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

    private let maxUnansweredHeartbeats = 2
    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var joinRef: String?
    private var pendingHeartbeatRefs: Set<String> = []
    private var unansweredHeartbeats = 0
    private var refCounter = 0
    private var isStopped = true
    private var reconnectAttempt = 0
    private var authRejectionCount = 0
    private var streamGeneration: UInt64 = 0
    private var continuation: AsyncStream<MaintenanceRealtimeEvent>.Continuation?

    public init(config: YabaConfig) {
        self.config = config
    }

    public func watchMaintenance() -> AsyncStream<MaintenanceRealtimeEvent> {
        stop()
        streamGeneration &+= 1
        let gen = streamGeneration
        isStopped = false
        reconnectAttempt = 0
        let stream = AsyncStream<MaintenanceRealtimeEvent> { cont in
            self.continuation = cont
            cont.onTermination = { [weak self] _ in
                Task { await self?.stopIfCurrent(generation: gen) }
            }
        }
        Task { await connect() }
        return stream
    }

    private func stopIfCurrent(generation: UInt64) {
        guard generation == streamGeneration else { return }
        stop()
    }

    public func stop() {
        isStopped = true
        joinRef = nil
        pendingHeartbeatRefs.removeAll()
        unansweredHeartbeats = 0
        authRejectionCount = 0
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
        pendingHeartbeatRefs.removeAll()
        unansweredHeartbeats = 0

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
                        ["event": "*", "schema": "public", "table": "app_maintenance_state", "filter": "app_type=eq.\(config.appTarget.rawValue)"]
                    ],
                    "private": false
                ],
                "access_token": config.publishableKey
            ],
            "ref": ref
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: envelope),
              let joinJson = String(data: data, encoding: .utf8) else {
            return
        }

        do {
            try await task.send(.string(joinJson))
            guard !isStopped, socketTask === task else { return }
            heartbeatTask?.cancel()
            heartbeatTask = Task {
                while !Task.isCancelled && !isStopped && socketTask === task {
                    try? await Task.sleep(nanoseconds: 25_000_000_000)
                    guard !Task.isCancelled && !isStopped && socketTask === task else { break }
                    if !pendingHeartbeatRefs.isEmpty {
                        unansweredHeartbeats += 1
                        if unansweredHeartbeats >= maxUnansweredHeartbeats {
                            handleDisconnect(for: task)
                            break
                        }
                    }
                    self.refCounter += 1
                    let hbRef = "\(self.refCounter)"
                    pendingHeartbeatRefs.insert(hbRef)
                    do {
                        try await task.send(.string("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\"\(hbRef)\"}"))
                    } catch {
                        handleDisconnect(for: task)
                        break
                    }
                }
            }
            receiveTask?.cancel()
            receiveTask = Task {
                while !Task.isCancelled && !isStopped && socketTask === task {
                    do {
                        let msg = try await task.receive()
                        guard !isStopped && socketTask === task else { break }
                        if case .string(let text) = msg,
                           let d = text.data(using: .utf8),
                           let json = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let ev = json["event"] as? String {
                            let top = json["topic"] as? String ?? ""
                            let replyRef = json["ref"] as? String
                            let pay = json["payload"] as? [String: Any] ?? [:]

                            if ev == "postgres_changes" {
                                continuation?.yield(.maintenanceChanged)
                            } else if ev == "phx_reply" {
                                if let replyRef, pendingHeartbeatRefs.remove(replyRef) != nil {
                                    unansweredHeartbeats = 0
                                } else if top == "phoenix" {
                                    unansweredHeartbeats = 0
                                } else if top == topic {
                                    let status = (pay["status"] as? String)?.lowercased()
                                    if status == "ok", replyRef == joinRef {
                                        reconnectAttempt = 0
                                        authRejectionCount = 0
                                        continuation?.yield(.subscribed)
                                    } else if status == "error" {
                                        authRejectionCount += 1
                                        let terminal = isPhoenixAuthRejection(pay) || authRejectionCount >= maxPhoenixAuthRejections
                                        handleDisconnect(for: task, terminal: terminal)
                                        break
                                    }
                                }
                            } else if ev == "phx_error" || ev == "phx_close" {
                                handleDisconnect(for: task)
                                break
                            }
                        }
                    } catch {
                        handleDisconnect(for: task)
                        break
                    }
                }
            }
        } catch {
            handleDisconnect(for: task)
        }
    }

    private func handleDisconnect(for task: URLSessionWebSocketTask, terminal: Bool = false) {
        guard !isStopped, socketTask === task else { return }
        heartbeatTask?.cancel()
        heartbeatTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
        continuation?.yield(.disconnected)
        if terminal {
            isStopped = true
            reconnectTask?.cancel()
            reconnectTask = nil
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
