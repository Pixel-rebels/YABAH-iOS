import SwiftUI
import YabaCore

/// 1:1 SwiftUI parity with `TripChatScreen.kt` + `TripChatRealtimeClient`.
struct TripChatView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary

    @State private var messages: [TripChatMessage] = []
    @State private var draftText: String = ""
    @State private var isLoading: Bool = true
    @State private var isSending: Bool = false
    @State private var errorMessage: String?
    @State private var realtimeConnected: Bool = false
    @State private var chatClient: TripChatRealtimeClient?

    private var quickReplies: [String] {
        [
            language.tr("أنا عند الباب", "I'm at the door", "من لە لای دەرگام"),
            language.tr("انتظرني دقيقتين", "Wait 2 minutes", "دوو خولەک چاوەڕێم بە"),
            language.tr("اتصل بي", "Call me", "پەیوەندیم پێوە بکە"),
            language.tr("أين وصلت كابتن؟", "Where are you, captain?", "گەیشتیتە کوێ کاپتن؟")
        ]
    }

    private var isReadOnly: Bool {
        !trip.stage.isCommunicationActive
    }

    private var currentUserId: String {
        sessionStore.currentSession?.userId ?? ""
    }

    var body: some View {
        let counterpartyName = trip.captain?.fullName ?? language.tr("كابتن يابة", "Yaba Captain")

        NavigationStack {
            VStack(spacing: 0) {
                if let errorMessage {
                    HStack {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                        Spacer()
                        Button {
                            self.errorMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(YabaColors.dangerRed)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(YabaColors.dangerSurface)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if isLoading {
                                ProgressView()
                                    .padding(24)
                            } else if messages.isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "bubble.left.and.bubble.right.fill")
                                        .font(.system(size: 32))
                                        .foregroundColor(YabaColors.turquoise.opacity(0.6))
                                    Text(
                                        isReadOnly
                                            ? language.tr("لا توجد رسائل مسجلة لهذه الرحلة.", "No messages recorded for this trip.")
                                            : language.tr("تواصل مع الكابتن لتنسيق الوصول.", "Message your captain to coordinate pickup.")
                                    )
                                    .font(YabaTypography.bodyMedium)
                                    .foregroundColor(palette.onSurfaceVariant)
                                }
                                .padding(36)
                            } else {
                                ForEach(messages) { msg in
                                    let isMine = !currentUserId.isEmpty && msg.senderId == currentUserId
                                    chatBubble(msg: msg, isMine: isMine)
                                        .id(msg.id)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    }
                    .onChange(of: messages.count) { _ in
                        if let last = messages.last {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                Divider()

                if isReadOnly {
                    HStack {
                        Image(systemName: "lock.fill")
                            .foregroundColor(palette.onSurfaceVariant)
                        Text(
                            language.tr(
                                "انتهى المشوار. تبقى المحادثة للقراءة فقط لمدة 30 يوماً.",
                                "Trip ended. Chat remains read-only for 30 days."
                            )
                        )
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .background(palette.surfaceVariant)
                } else {
                    VStack(spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(quickReplies, id: \.self) { chip in
                                    Button {
                                        Task { await sendMessage(chip) }
                                    } label: {
                                        Text(chip)
                                            .font(YabaTypography.labelMediumBold)
                                            .foregroundColor(palette.accentText)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(palette.accentBg))
                                            .overlay(Capsule().stroke(YabaColors.turquoise.opacity(0.35), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                        }

                        HStack(spacing: 8) {
                            TextField(language.tr("اكتب رسالتك هنا…", "Type your message…", "نامەکەت لێرە بنووسە…"), text: $draftText)
                                .font(YabaTypography.bodyLarge)
                                .padding(.horizontal, 16)
                                .frame(height: 46)
                                .background(Capsule().fill(palette.surfaceVariant))
                                .overlay(Capsule().stroke(palette.outline, lineWidth: 1))

                            let canSend = !isSending && !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            Button {
                                let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !text.isEmpty else { return }
                                draftText = ""
                                Task { await sendMessage(text) }
                            } label: {
                                Image(systemName: "paperplane.fill")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(YabaColors.pureWhite)
                                    .frame(width: 46, height: 46)
                                    .background(Circle().fill(canSend ? palette.primary : palette.onSurfaceVariant.opacity(0.4)))
                            }
                            .disabled(!canSend)
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                    }
                    .padding(.top, 8)
                    .background(palette.surface)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(counterpartyName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                if !isReadOnly {
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        Button {
                            Task { await triggerCallOrSms(isSms: false) }
                        } label: {
                            Image(systemName: "phone.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(palette.accentText)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(palette.accentBg))
                                .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                        }
                        .accessibilityLabel(language.tr("اتصال", "Call", "پەیوەندی"))
                    }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .task {
            await loadMessages()
            await startChatRealtime()
        }
        .onDisappear {
            if let client = chatClient {
                Task { await client.stop() }
            }
        }
    }

    @ViewBuilder
    private func chatBubble(msg: TripChatMessage, isMine: Bool) -> some View {
        let outgoingFill = palette.isDark ? Color(hex: 0x14382B) : YabaColors.baghdadGreen
        let outgoingBorder = palette.isDark ? YabaColors.baghdadGreenBright.opacity(0.45) : Color.clear

        HStack {
            if isMine { Spacer(minLength: 48) }

            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                Text(msg.body)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(isMine ? YabaColors.pureWhite : palette.onSurface)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isMine ? outgoingFill : palette.surfaceElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isMine ? outgoingBorder : palette.outline, lineWidth: 1)
                    )

                HStack(spacing: 4) {
                    if !msg.createdAt.isEmpty {
                        Text(YabaDateParser.formatLocalTimeHHMM(msg.createdAt))
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(palette.onSurfaceVariant)
                            .yabaTabularNumerals()
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    if isMine {
                        Text(
                            msg.readAt != nil
                                ? language.tr("تمت القراءة", "Read")
                                : language.tr("تم الإرسال", "Sent")
                        )
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(msg.readAt != nil ? palette.accentText : palette.onSurfaceVariant)
                    }
                }
            }

            if !isMine { Spacer(minLength: 48) }
        }
    }

    private func loadMessages() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await sessionStore.apiClient.fetchTripMessages(tripId: trip.tripId, limit: 60)
            messages = fetched.sorted { $0.createdAt < $1.createdAt }
            try? await sessionStore.apiClient.markTripMessagesRead(tripId: trip.tripId)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func startChatRealtime() async {
        let client = TripChatRealtimeClient(
            config: sessionStore.config,
            authInterceptor: sessionStore.apiClient.authInterceptor
        )
        chatClient = client
        let stream = await client.watchChat(tripId: trip.tripId)
        for await event in stream {
            switch event {
            case .subscribed:
                realtimeConnected = true
            case .messageRow(let id, let senderId, let body, let createdAt, let readAt, let clientMsgId):
                let incoming = TripChatMessage(
                    id: id,
                    tripId: trip.tripId,
                    senderId: senderId,
                    clientMessageId: clientMsgId,
                    body: body,
                    createdAt: createdAt,
                    readAt: readAt
                )
                upsertMessage(incoming)
                if senderId != currentUserId {
                    try? await sessionStore.apiClient.markTripMessagesRead(tripId: trip.tripId)
                }
            case .messagePing:
                if let fetched = try? await sessionStore.apiClient.fetchTripMessages(tripId: trip.tripId, limit: 60) {
                    messages = fetched.sorted { $0.createdAt < $1.createdAt }
                }
            case .readReceipt:
                if let fetched = try? await sessionStore.apiClient.fetchTripMessages(tripId: trip.tripId, limit: 60) {
                    messages = fetched.sorted { $0.createdAt < $1.createdAt }
                }
            case .disconnected:
                realtimeConnected = false
            }
        }
    }

    private func upsertMessage(_ incoming: TripChatMessage) {
        if let idx = messages.firstIndex(where: { $0.id == incoming.id || (incoming.clientMessageId != nil && $0.clientMessageId == incoming.clientMessageId) }) {
            messages[idx] = incoming
        } else {
            messages.append(incoming)
        }
    }

    private func sendMessage(_ body: String) async {
        isSending = true
        defer { isSending = false }
        let cid = UUID().uuidString
        do {
            if let sent = try await sessionStore.apiClient.sendTripMessage(
                tripId: trip.tripId,
                body: body,
                clientMessageId: cid
            ) {
                upsertMessage(sent)
                await chatClient?.sendBroadcast(
                    event: "trip_message_ping",
                    payload: [
                        "trip_id": trip.tripId,
                        "sender_id": currentUserId,
                        "client_message_id": cid
                    ]
                )
            }
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func triggerCallOrSms(isSms: Bool) async {
        do {
            let contact = try await sessionStore.apiClient.fetchActiveTripContact(tripId: trip.tripId)
            guard let phone = contact.phoneNumber?.filter({ $0.isNumber || $0 == "+" }), !phone.isEmpty else {
                errorMessage = language.tr("رقم التواصل غير متاح لهذه الرحلة حالياً.", "Contact number is unavailable for this trip right now.")
                return
            }
            if isSms {
                guard contact.smsAllowed, let url = URL(string: "sms:\(phone)") else { return }
                openURL(url)
            } else {
                guard contact.callAllowed, let url = URL(string: "tel:\(phone)") else { return }
                openURL(url)
            }
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}
