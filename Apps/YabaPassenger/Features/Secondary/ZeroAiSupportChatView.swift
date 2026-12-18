import SwiftUI
import YabaCore

private struct LocalSupportEntry: Identifiable {
    let id = UUID()
    let senderLabel: String
    let body: String
    let isFromUser: Bool
    let suggestsEscalation: Bool
}

/// 1:1 SwiftUI parity with `ZeroAiSupportChatSheet.kt`.
struct ZeroAiSupportChatView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @State private var quickReplies: [SupportQuickReplyItem] = []
    @State private var localEntries: [LocalSupportEntry] = []
    @State private var activeTicket: SupportTicketItem?
    @State private var ticketMessages: [SupportMessageItem] = []
    @State private var draftText: String = ""
    @State private var isLoading = true
    @State private var isSending = false
    @State private var errorMessage: String?

    private var currentUserId: String {
        sessionStore.currentSession?.userId ?? ""
    }

    var body: some View {
        let isArabic = language.isRTL

        NavigationStack {
            VStack(spacing: 0) {
                if let ticket = activeTicket {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ticket.subject)
                                .font(YabaTypography.titleSmallExtraBold)
                            Text("الحالة: \(ticket.status)")
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(palette.accentText)
                        }
                        Spacer()
                        Button(isArabic ? "الردود السريعة" : "Quick FAQs") {
                            activeTicket = nil
                        }
                        .font(YabaTypography.labelMediumBold)
                    }
                    .padding(12)
                    .background(palette.accentBg)
                }

                ScrollView {
                    LazyVStack(spacing: 10) {
                        if let ticket = activeTicket {
                            if ticketMessages.isEmpty {
                                Text("تم فتح التذكرة، اكتب رسالتك لفريق الدعم بالأسفل.")
                                    .font(YabaTypography.bodyMedium)
                                    .foregroundColor(palette.onSurfaceVariant)
                                    .padding(24)
                            } else {
                                ForEach(ticketMessages) { msg in
                                    let mine = !currentUserId.isEmpty && msg.senderId == currentUserId
                                    bubble(sender: mine ? "أنت" : "رد فريق الدعم", text: msg.body, isMine: mine)
                                }
                            }
                            let _ = ticket
                        } else {
                            if localEntries.isEmpty {
                                bubble(
                                    sender: "رد تلقائي من يابه",
                                    text: "أهلاً بك في دعم تكسي يابه والمفقودات. اختر سؤالاً من القائمة أو اكتب مشكلتك وسنساعدك فوراً.",
                                    isMine: false
                                )
                            } else {
                                ForEach(localEntries) { entry in
                                    bubble(sender: entry.senderLabel, text: entry.body, isMine: entry.isFromUser)
                                }
                            }
                        }
                    }
                    .padding(14)
                }

                if activeTicket == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("أسئلة سريعة (رد فوري):")
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurfaceVariant)
                            .padding(.horizontal, 14)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(quickReplies) { qr in
                                    Button {
                                        localEntries.append(LocalSupportEntry(senderLabel: "أنت", body: qr.questionAr, isFromUser: true, suggestsEscalation: false))
                                        localEntries.append(LocalSupportEntry(senderLabel: "رد تلقائي من يابه", body: qr.answerAr, isFromUser: false, suggestsEscalation: qr.suggestsTicket))
                                    } label: {
                                        Text(qr.questionAr)
                                            .font(YabaTypography.labelMediumBold)
                                            .foregroundColor(palette.accentText)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(palette.accentBg))
                                    }
                                    .buttonStyle(.plain)
                                }

                                Button {
                                    Task { await escalateToAdmin(subject: "تواصل مع إدارة يابه", initialMessage: "أريد التحدث مع فريق الإدارة والدعم.") }
                                } label: {
                                    Text("أريد أحچي ويا الإدارة")
                                        .font(YabaTypography.labelMediumExtraBold)
                                        .foregroundColor(YabaColors.pureWhite)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(YabaColors.darkCharcoal))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                    .padding(.vertical, 8)
                    .background(palette.surfaceVariant)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.dangerRed)
                        .padding(.horizontal, 14)
                }

                Divider()

                HStack(spacing: 8) {
                    TextField(
                        activeTicket == nil
                            ? "اكتب مشكلتك أو «أريد أحچي ويا الإدارة»..."
                            : "اكتب ردك لفريق الدعم...",
                        text: $draftText
                    )
                    .font(YabaTypography.bodyLarge)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surfaceVariant))

                    Button {
                        let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        draftText = ""
                        Task { await sendInput(text) }
                    } label: {
                        Text("إرسال")
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 14).fill(YabaColors.turquoise))
                    }
                    .disabled(isSending || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(12)
                .background(palette.surface)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("دعم يابه والمفقودات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await loadInitial() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .task {
                await loadInitial()
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    @ViewBuilder
    private func bubble(sender: String, text: String, isMine: Bool) -> some View {
        HStack {
            if isMine { Spacer(minLength: 44) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 3) {
                Text(sender)
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.onSurfaceVariant)
                Text(text)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(isMine ? YabaColors.pureWhite : palette.onSurface)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(isMine ? YabaColors.turquoise : palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(isMine ? Color.clear : palette.outline, lineWidth: 1))
            }
            if !isMine { Spacer(minLength: 44) }
        }
    }

    private func loadInitial() async {
        isLoading = true
        defer { isLoading = false }
        let fetched = (try? await sessionStore.apiClient.fetchSupportQuickReplies(role: .passenger)) ?? []
        quickReplies = fetched
        if let ticket = activeTicket {
            ticketMessages = (try? await sessionStore.apiClient.fetchSupportMessages(ticketId: ticket.id)) ?? []
        }
    }

    private func sendInput(_ text: String) async {
        if let ticket = activeTicket {
            isSending = true
            defer { isSending = false }
            do {
                if let msg = try await sessionStore.apiClient.replySupportTicket(ticketId: ticket.id, message: text) {
                    ticketMessages.append(msg)
                }
            } catch let apiError as ApiError {
                errorMessage = apiError.localizedMessage(isArabic: true)
            } catch {
                errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
            }
            return
        }

        if text.contains("الإدارة") || text.contains("الادارة") || text.contains("مفقود") || text.contains("ضاع") {
            await escalateToAdmin(subject: "بلاغ دعم / مفقودات", initialMessage: text)
        } else {
            localEntries.append(LocalSupportEntry(senderLabel: "أنت", body: text, isFromUser: true, suggestsEscalation: false))
            localEntries.append(LocalSupportEntry(
                senderLabel: "دعم يابه",
                body: "تم تسجيل استفسارك. إذا أردت فتح تذكرة مباشرة مع الإدارة اضغط على «أريد أحچي ويا الإدارة».",
                isFromUser: false,
                suggestsEscalation: true
            ))
        }
    }

    private func escalateToAdmin(subject: String, initialMessage: String) async {
        errorMessage = nil
        isSending = true
        defer { isSending = false }
        let req = OpenSupportTicketRequest(
            userRole: "passenger",
            category: "other",
            subject: subject,
            message: initialMessage
        )
        do {
            if let created = try await sessionStore.apiClient.createSupportTicket(req) {
                activeTicket = created
                ticketMessages = (try? await sessionStore.apiClient.fetchSupportMessages(ticketId: created.id)) ?? []
            }
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: true)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
        }
    }
}
