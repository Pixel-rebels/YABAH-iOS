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
    private let palette = YabaSemanticPalette.light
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
        NavigationStack {
            VStack(spacing: 0) {
                if let ticket = activeTicket {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ticket.subject)
                                .font(YabaTypography.titleSmallExtraBold)
                            Text(
                                language.tr(
                                    "الحالة: \(ticket.status)",
                                    "Status: \(ticket.status)",
                                    "دۆخ: \(ticket.status)"
                                )
                            )
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(palette.accentText)
                        }
                        Spacer()
                        Button(language.tr("الردود السريعة", "Quick FAQs")) {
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
                                Text(language.tr("تم فتح التذكرة، اكتب رسالتك لفريق الدعم بالأسفل.", "Ticket opened. Write your message to support below."))
                                    .font(YabaTypography.bodyMedium)
                                    .foregroundColor(palette.onSurfaceVariant)
                                    .padding(24)
                            } else {
                                ForEach(ticketMessages) { msg in
                                    let mine = !currentUserId.isEmpty && msg.senderId == currentUserId
                                    bubble(
                                        sender: mine
                                            ? language.tr("أنت", "You")
                                            : language.tr("رد فريق الدعم", "Support team reply"),
                                        text: msg.body,
                                        isMine: mine
                                    )
                                }
                            }
                            let _ = ticket
                        } else {
                            if localEntries.isEmpty {
                                bubble(
                                    sender: language.tr("رد تلقائي من يابه", "YABA Auto Reply"),
                                    text: language.tr(
                                        "أهلاً بك في دعم تكسي يابه والمفقودات. اختر سؤالاً من القائمة أو اكتب مشكلتك وسنساعدك فوراً.",
                                        "Welcome to YABA Support & Lost Items. Pick a question below or describe your issue."
                                    ),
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
                        Text(language.tr("أسئلة سريعة (رد فوري):", "Quick questions (instant answer):"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurfaceVariant)
                            .padding(.horizontal, 14)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(quickReplies) { qr in
                                    Button {
                                        localEntries.append(LocalSupportEntry(
                                            senderLabel: language.tr("أنت", "You"),
                                            body: qr.questionAr,
                                            isFromUser: true,
                                            suggestsEscalation: false
                                        ))
                                        localEntries.append(LocalSupportEntry(
                                            senderLabel: language.tr("رد تلقائي من يابه", "YABA Auto Reply"),
                                            body: qr.answerAr,
                                            isFromUser: false,
                                            suggestsEscalation: qr.suggestsTicket
                                        ))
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
                                    Task {
                                        await escalateToAdmin(
                                            subject: language.tr("تواصل مع إدارة يابه", "Contact YABA Support"),
                                            initialMessage: language.tr("أريد التحدث مع فريق الإدارة والدعم.", "I want to speak with the support team.")
                                        )
                                    }
                                } label: {
                                    Text(language.tr("أريد أحچي ويا الإدارة", "Talk to support team"))
                                        .font(YabaTypography.labelMediumExtraBold)
                                        .foregroundColor(YabaColors.pureWhite)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(YabaColors.baghdadGreen))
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
                            ? language.tr("اكتب مشكلتك أو «أريد أحچي ويا الإدارة»...", "Describe your issue or tap Talk to support team...")
                            : language.tr("اكتب ردك لفريق الدعم...", "Write your reply to support..."),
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
                        Text(language.tr("إرسال", "Send"))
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
            .navigationTitle(language.tr("دعم يابه والمفقودات", "YABA Support & Lost Items"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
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
        .environment(\.yabaPalette, YabaSemanticPalette.light)
        .preferredColorScheme(.light)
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
                errorMessage = apiError.localizedMessage(for: language)
            } catch {
                errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
            }
            return
        }

        if text.contains("الإدارة") || text.contains("الادارة") || text.contains("مفقود") || text.contains("ضاع") {
            await escalateToAdmin(subject: language.tr("بلاغ دعم / مفقودات", "Support / Lost Item Report"), initialMessage: text)
        } else {
            localEntries.append(LocalSupportEntry(senderLabel: language.tr("أنت", "You"), body: text, isFromUser: true, suggestsEscalation: false))
            localEntries.append(LocalSupportEntry(
                senderLabel: language.tr("دعم يابه", "YABA Support"),
                body: language.tr(
                    "تم تسجيل استفسارك. إذا أردت فتح تذكرة مباشرة مع الإدارة اضغط على «أريد أحچي ويا الإدارة».",
                    "Your inquiry was recorded. To open a direct ticket with support, tap Talk to support team."
                ),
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
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}
