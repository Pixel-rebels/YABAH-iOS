import SwiftUI
import YabaCore

/// Asks why the passenger cancels (Android `YabaCancelReasonSheet`). The reasons follow the live trip,
/// also when a captain accepts while the sheet is open.
struct CancelReasonSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary
    let gracePeriodSeconds: Int
    let onCancelled: (ControlledCancelResult) -> Void
    /// The server says that this trip is over, so there is nothing left to cancel.
    let onAlreadyOver: () -> Void
    let onRefreshTrip: () async -> Void

    @State private var selected: PassengerCancelReason?
    @State private var note = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var noteFocused: Bool

    private var stage: TripCancelStage { TripCancelStage(stage: trip.stage) }

    var body: some View {
        let v2 = YabaV2Palette(isDark: palette.isDark)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(language.tr("ليش حاب تلغي الكروة؟", "Why are you cancelling?", "بۆچی دەتەوێت گەشتەکە هەڵبوەشێنیتەوە؟"))
                    .font(YabaTypography.titleLargeExtraBold)
                    .foregroundColor(v2.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                closeButton(v2)
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    if stage == .afterAccept {
                        graceHint(v2)
                    }
                    ForEach(PassengerCancelReason.list(for: stage)) { reason in
                        reasonCard(reason, v2)
                    }
                    if selected?.takesNote == true {
                        noteField(v2)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.vertical, 1)
            }
            .scrollDismissesKeyboard(.interactively)

            if let errorMessage {
                Text(errorMessage)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(v2.dangerText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 4) {
                confirmButton(v2)
                Button {
                    dismiss()
                } label: {
                    Text(language.tr("تراجع والبقاء بالرحلة", "Go back and keep my ride", "گەڕانەوە و مانەوە لە گەشتەکە"))
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(v2.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, 8)
        .background(v2.sheet.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
        .presentationDetents([.fraction(0.82), .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSubmitting)
        .onChange(of: stage) { _ in selected = nil }
    }

    private func closeButton(_ v2: YabaV2Palette) -> some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(v2.textPrimary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(v2.chip))
                .overlay(Circle().stroke(v2.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
        .accessibilityLabel(language.tr("إغلاق", "Close", "داخستن"))
    }

    private func graceHint(_ v2: YabaV2Palette) -> some View {
        Text(
            language.tr(
                "فترة السماح للإلغاء بدون مخالفة: \(gracePeriodSeconds) ثانية من قبول الطلب.",
                "Penalty-free grace period: \(gracePeriodSeconds) seconds after acceptance.",
                "ماوەی ڕێگەپێدراو بۆ هەڵوەشاندنەوە بێ سزا: \(gracePeriodSeconds) چرکە دوای قەبووڵکردن."
            )
        )
        .font(YabaTypography.bodySmallBold)
        .foregroundColor(v2.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reasonCard(_ reason: PassengerCancelReason, _ v2: YabaV2Palette) -> some View {
        let isSelected = selected == reason
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            YabaHaptics.impact(.light)
            errorMessage = nil
            withAnimation(.easeInOut(duration: 0.25)) { selected = reason }
            if !reason.takesNote { noteFocused = false }
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .stroke(isSelected ? YabaV2Palette.emeraldBright : v2.textSecondary, lineWidth: 1.8)
                    .frame(width: 19, height: 19)
                    .overlay(
                        Circle()
                            .fill(YabaV2Palette.emeraldBright)
                            .frame(width: 10, height: 10)
                            .opacity(isSelected ? 1 : 0)
                    )
                Text(reason.label(for: language))
                    .font(isSelected ? YabaTypography.bodyLargeBold : YabaTypography.bodyLargeMedium)
                    .foregroundColor(v2.textPrimary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(shape.fill(isSelected ? v2.selectedFill : v2.chip))
            .overlay(
                shape.stroke(isSelected ? YabaV2Palette.emeraldBright : v2.border, lineWidth: isSelected ? 1.6 : 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func noteField(_ v2: YabaV2Palette) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .trailing, spacing: 4) {
            TextField(
                language.tr("اكتب السبب باختصار...", "Briefly write the reason...", "هۆکارەکە بە کورتی بنووسە..."),
                text: $note,
                axis: .vertical
            )
            .lineLimit(2...4)
            .font(YabaTypography.bodyLarge)
            .foregroundColor(v2.textPrimary)
            .focused($noteFocused)
            .disabled(isSubmitting)
            .padding(14)
            .background(shape.fill(v2.chip))
            .overlay(shape.stroke(noteFocused ? YabaV2Palette.emeraldBright : v2.border, lineWidth: noteFocused ? 1.6 : 1))
            .onChange(of: note) { text in
                if text.count > PassengerCancelReason.maxNoteLength {
                    note = String(text.prefix(PassengerCancelReason.maxNoteLength))
                }
            }

            Text("\(note.count)/\(PassengerCancelReason.maxNoteLength)")
                .font(YabaTypography.labelSmall)
                .yabaTabularNumerals()
                .foregroundColor(v2.textSecondary)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func confirmButton(_ v2: YabaV2Palette) -> some View {
        let isReady = selected != nil
        return Button {
            Task { await submit() }
        } label: {
            ZStack {
                if isSubmitting {
                    ProgressView().tint(.white)
                } else {
                    Text(language.tr("تأكيد الإلغاء", "Confirm cancellation", "دڵنیاکردنەوەی هەڵوەشاندنەوە"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(isReady ? .white : v2.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isReady ? YabaV2Palette.danger.opacity(isSubmitting ? 0.75 : 1) : v2.chip)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isReady || isSubmitting)
    }

    private func submit() async {
        guard !isSubmitting, let reason = selected else { return }
        noteFocused = false
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let result = try await sessionStore.apiClient.cancelPassengerTripControlled(
                tripId: trip.tripId,
                reasonCode: reason.code,
                reasonNote: reason.note(from: note),
                reasonText: reason.labelAr,
                // A captain who accepts at this very moment wins: the passenger is told instead of losing the ride
                onlyIfSearching: stage == .beforeAccept,
                cancelStage: stage
            )
            onCancelled(result)
        } catch let apiError as ApiError {
            await handle(apiError)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func handle(_ error: ApiError) async {
        if error.errorCode?.uppercased() == "TRIP_ALREADY_ACCEPTED" {
            await onRefreshTrip()
            errorMessage = language.tr(
                "الكابتن قَبِل طلبك! رحلتك الآن فعّالة.",
                "A captain accepted your ride! Your trip is now active.",
                "کاپتن داواکارییەکەتی قبوڵ کرد! گەشتەکەت ئێستا چالاکە."
            )
            return
        }
        if error.statusCode == 404 {
            onAlreadyOver()
            return
        }
        if let current = try? await sessionStore.apiClient.fetchTripDetails(tripId: trip.tripId),
           current.stage.isTerminal {
            onAlreadyOver()
            return
        }
        errorMessage = error.localizedMessage(for: language)
    }
}
