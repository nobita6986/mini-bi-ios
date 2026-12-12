import SwiftUI
import UIKit
import SafariServices

// MARK: - Universal Keyboard Dismissal Utilities

public enum KeyboardDismissal {
    public static func dismiss() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }
}

private final class NonCancelingKeyboardDismissGesture: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        self.cancelsTouchesInView = false
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
        self.delegate = self
    }

    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        if recognizer.state == .ended {
            KeyboardDismissal.dismiss()
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var current: UIView? = touch.view
        while let view = current {
            if view is UITextField || view is UITextView {
                return false
            }
            let typeName = String(describing: type(of: view))
            if typeName.contains("Keyboard") || typeName.contains("InputSet") {
                return false
            }
            current = view.superview
        }
        return true
    }
}

private struct WindowTapKeyboardDismissInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = PassthroughInstallerView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        (uiView as? PassthroughInstallerView)?.installIfNeeded()
    }

    private final class PassthroughInstallerView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            installIfNeeded()
        }

        func installIfNeeded() {
            if let win = self.window {
                attachRecognizer(to: win)
            }
            var responder: UIResponder? = self.next
            while let r = responder {
                if let vc = r as? UIViewController, let rootView = vc.view {
                    attachRecognizer(to: rootView)
                    break
                }
                responder = r.next
            }
        }

        private func attachRecognizer(to targetView: UIView) {
            let alreadyInstalled = (targetView.gestureRecognizers ?? []).contains {
                $0 is NonCancelingKeyboardDismissGesture
            }
            guard !alreadyInstalled else { return }
            let gesture = NonCancelingKeyboardDismissGesture(target: nil, action: nil)
            gesture.addTarget(gesture, action: #selector(NonCancelingKeyboardDismissGesture.handleTap(_:)))
            targetView.addGestureRecognizer(gesture)
        }
    }
}

public extension View {
    func dismissKeyboardOnTapOutside() -> some View {
        self
            .background(WindowTapKeyboardDismissInstaller().frame(width: 0, height: 0))
            .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - Mini BI Theme Palettes & Semantic Colors
// Mirrors Android's `ui/theme/Color.kt` 100%

public struct MiniBiThemePalette: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let primary: Color
    public let primaryLight: Color
    public let primaryDark: Color
    public let accent: Color
    public let background: Color
    public let surface: Color
    public let topBar: Color
    public let topBarBorder: Color

    public init(
        id: String,
        name: String,
        primary: Color,
        primaryLight: Color,
        primaryDark: Color,
        accent: Color,
        background: Color,
        surface: Color,
        topBar: Color = Color(hex: 0xFFF8F3),
        topBarBorder: Color = Color(hex: 0xF2DFD0)
    ) {
        self.id = id
        self.name = name
        self.primary = primary
        self.primaryLight = primaryLight
        self.primaryDark = primaryDark
        self.accent = accent
        self.background = background
        self.surface = surface
        self.topBar = topBar
        self.topBarBorder = topBarBorder
    }
}

public enum MiniBiThemes {
    public static let hrPartner = MiniBiThemePalette(
        id: "hr-partner",
        name: "HRP Brand Orange (Mặc định)",
        primary: Color(hex: 0xEA580C),
        primaryLight: Color(hex: 0xFFF1E6),
        primaryDark: Color(hex: 0x9A3412),
        accent: Color(hex: 0xC2410C),
        background: Color(hex: 0xF8F7F5),
        surface: .white,
        topBar: Color(hex: 0xFFF8F3),
        topBarBorder: Color(hex: 0xF2DFD0)
    )

    public static let indigoCorporate = MiniBiThemePalette(
        id: "indigo-corporate",
        name: "Indigo Corporate",
        primary: Color(hex: 0x3949AB),
        primaryLight: Color(hex: 0xE8EAF6),
        primaryDark: Color(hex: 0x1A237E),
        accent: Color(hex: 0x303F9F),
        background: Color(hex: 0xF4F6FA),
        surface: .white,
        topBar: Color(hex: 0xF7F8FC),
        topBarBorder: Color(hex: 0xD9DFF0)
    )

    public static let oceanTrust = MiniBiThemePalette(
        id: "ocean-trust",
        name: "Ocean Trust",
        primary: Color(hex: 0x0077B6),
        primaryLight: Color(hex: 0xE0F4FF),
        primaryDark: Color(hex: 0x023E8A),
        accent: Color(hex: 0x005F92),
        background: Color(hex: 0xF2F8FC),
        surface: .white,
        topBar: Color(hex: 0xF4FAFE),
        topBarBorder: Color(hex: 0xCCE5F6)
    )

    public static let emeraldGrowth = MiniBiThemePalette(
        id: "emerald-growth",
        name: "Emerald Growth",
        primary: Color(hex: 0x047857),
        primaryLight: Color(hex: 0xE6F7F1),
        primaryDark: Color(hex: 0x064E3B),
        accent: Color(hex: 0x065F46),
        background: Color(hex: 0xF2F7F5),
        surface: .white,
        topBar: Color(hex: 0xF4FAF7),
        topBarBorder: Color(hex: 0xCCE8DC)
    )

    public static let executiveGold = MiniBiThemePalette(
        id: "executive-gold",
        name: "Executive Gold",
        primary: Color(hex: 0xB45309),
        primaryLight: Color(hex: 0xFFF3DC),
        primaryDark: Color(hex: 0x78350F),
        accent: Color(hex: 0x92400E),
        background: Color(hex: 0xF8F6F2),
        surface: .white,
        topBar: Color(hex: 0xFCF8F2),
        topBarBorder: Color(hex: 0xEDE0CC)
    )

    public static let all: [MiniBiThemePalette] = [
        hrPartner,
        indigoCorporate,
        oceanTrust,
        emeraldGrowth,
        executiveGold
    ]

    public static func byId(_ id: String?) -> MiniBiThemePalette {
        guard let id else { return hrPartner }
        return all.first(where: { $0.id == id }) ?? hrPartner
    }
}

public enum SemanticColors {
    public static let successText = Color(hex: 0x166534)
    public static let successBg = Color(hex: 0xDCFCE7)
    public static let successBorder = Color(hex: 0x86EFAC)

    public static let warningText = Color(hex: 0x92400E)
    public static let warningBg = Color(hex: 0xFEF3C7)
    public static let warningBorder = Color(hex: 0xFDE68A)

    public static let dangerText = Color(hex: 0x991B1B)
    public static let dangerBg = Color(hex: 0xFEE2E2)
    public static let dangerBorder = Color(hex: 0xFCA5A5)

    public static let infoText = Color(hex: 0x1E40AF)
    public static let infoBg = Color(hex: 0xDBEAFE)
    public static let infoBorder = Color(hex: 0x93C5FD)

    public static let textPrimary = Color(hex: 0x0F172A)
    public static let textSecondary = Color(hex: 0x475569)
    public static let textMuted = Color(hex: 0x64748B)
    public static let borderSubtle = Color(hex: 0xE2E8F0)
    public static let surfaceMuted = Color(hex: 0xF5F4F2)

    // Visual Calm tokens (v1.1.7)
    public static let canvasCalm = Color(hex: 0xF6F7F9)
    public static let cardHairline = Color(hex: 0xE6E9EF)
    public static let chipIdleBg = Color(hex: 0xF1F3F7)
    public static let chipIdleText = Color(hex: 0x334155)
    public static let chipSelectedBg = Color(hex: 0xFFF1E6)
    public static let chipSelectedBorder = Color(hex: 0xFDBA74)
    public static let chipSelectedText = Color(hex: 0xC2410C)
    public static let switcherTrackBg = Color(hex: 0xECEFF4)
}

// MARK: - Appllama Design Tokens, Haptics & Reusable Modifiers

public enum HrpDesignTokens {
    /// Small chips, status badges (8pt continuous)
    public static let radiusXS: CGFloat = 8
    /// Inputs, secondary buttons, inner tiles (12pt continuous)
    public static let radiusMD: CGFloat = 12
    /// KPI, worker, report, and attendance cards (16pt continuous)
    public static let radiusCard: CGFloat = 16
    /// Login card, hero cards, bottom sheets (22pt continuous)
    public static let radiusHero: CGFloat = 22

    // Visual Calm color token mirrors
    public static let canvasCalm = SemanticColors.canvasCalm
    public static let cardHairline = SemanticColors.cardHairline
    public static let chipIdleBg = SemanticColors.chipIdleBg
    public static let chipIdleText = SemanticColors.chipIdleText
    public static let chipSelectedBg = SemanticColors.chipSelectedBg
    public static let chipSelectedBorder = SemanticColors.chipSelectedBorder
    public static let chipSelectedText = SemanticColors.chipSelectedText
    public static let switcherTrackBg = SemanticColors.switcherTrackBg
}

public enum HapticsManager {
    public static func selection() {
        runOnMain {
            let generator = UISelectionFeedbackGenerator()
            generator.prepare()
            generator.selectionChanged()
        }
    }

    public static func lightImpact() {
        runOnMain {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.prepare()
            generator.impactOccurred()
        }
    }

    public static func success() {
        runOnMain {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.success)
        }
    }

    public static func warning() {
        runOnMain {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.warning)
        }
    }

    public static func error() {
        runOnMain {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.error)
        }
    }

    private static func runOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }
}

public struct HrpPressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public var scaleAmount: CGFloat

    public init(scaleAmount: CGFloat = 0.97) {
        self.scaleAmount = scaleAmount
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        return configuration.label
            .scaleEffect(reduceMotion ? 1.0 : (isPressed ? scaleAmount : 1.0))
            .opacity(reduceMotion ? (isPressed ? 0.85 : 1.0) : 1.0)
            .brightness(reduceMotion ? 0 : (isPressed ? -0.02 : 0))
            .animation(
                reduceMotion
                    ? .easeOut(duration: 0.12)
                    : (isPressed
                        ? .easeOut(duration: 0.12)
                        : .spring(response: 0.28, dampingFraction: 0.78)),
                value: isPressed
            )
    }
}

private struct HrpSheetCornerRadiusModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.presentationCornerRadius(cornerRadius)
        } else {
            content
        }
    }
}

public extension View {
    func hrpCardSurface(
        cornerRadius: CGFloat = HrpDesignTokens.radiusCard,
        fill: Color = .white,
        borderColor: Color = SemanticColors.borderSubtle.opacity(0.85),
        lineWidth: CGFloat = 0.65,
        showShadow: Bool = true
    ) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: lineWidth)
            )
            .shadow(
                color: showShadow ? Color.black.opacity(0.04) : .clear,
                radius: 8,
                x: 0,
                y: 2
            )
    }

    func hrpMutedTile(
        cornerRadius: CGFloat = HrpDesignTokens.radiusMD,
        fill: Color = SemanticColors.surfaceMuted,
        borderColor: Color = SemanticColors.borderSubtle.opacity(0.7)
    ) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: 0.6)
            )
    }

    func hrpSheetPresentation(
        detents: Set<PresentationDetent> = [.medium, .large],
        cornerRadius: CGFloat = HrpDesignTokens.radiusHero
    ) -> some View {
        self
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .modifier(HrpSheetCornerRadiusModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Shared Appllama Round 2 Components (Date Navigator, Load More, Segmented Bar, Initials Avatar)

public struct HrpDateNavigatorBar: View {
    public let selectedDateIso: String
    public let todayDateIso: String
    public let allowFutureDates: Bool
    public let theme: MiniBiThemePalette
    public let onDateSelected: (String) -> Void

    @Namespace private var dateStripNamespace
    @State private var showCalendarSheet: Bool = false
    @State private var pickerDate: Date = Date()
    @State private var customWindowEndIso: String? = nil

    public init(
        selectedDateIso: String,
        todayDateIso: String = LeaveContract.todayVietnamIsoDate(),
        allowFutureDates: Bool = false,
        theme: MiniBiThemePalette,
        onDateSelected: @escaping (String) -> Void
    ) {
        self.selectedDateIso = selectedDateIso
        self.todayDateIso = todayDateIso
        self.allowFutureDates = allowFutureDates
        self.theme = theme
        self.onDateSelected = onDateSelected
    }

    public static var vietnamCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        cal.locale = Locale(identifier: "vi_VN")
        cal.firstWeekday = 2 // Monday (T2)
        return cal
    }

    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public static func resolveTodayIso(_ rawTodayIso: String) -> String {
        let clean = rawTodayIso.trimmingCharacters(in: .whitespacesAndNewlines)
        return LeaveContract.isValidIsoDate(clean) ? clean : LeaveContract.todayVietnamIsoDate()
    }

    private static func parseIsoStatic(_ iso: String) -> Date {
        isoFormatter.date(from: iso.trimmingCharacters(in: .whitespacesAndNewlines)) ?? Date()
    }

    private static func formatIsoStatic(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }

    public static func weekdayShortLabel(for date: Date, calendar: Calendar = vietnamCalendar) -> String {
        switch calendar.component(.weekday, from: date) {
        case 2: return "T2"
        case 3: return "T3"
        case 4: return "T4"
        case 5: return "T5"
        case 6: return "T6"
        case 7: return "T7"
        default: return "CN"
        }
    }

    private func parseIso(_ iso: String) -> Date {
        Self.parseIsoStatic(iso)
    }

    private func formatIso(_ date: Date) -> String {
        Self.formatIsoStatic(date)
    }

    public var resolvedTodayIso: String {
        Self.resolveTodayIso(todayDateIso)
    }

    private var effectiveSelectedDateIso: String {
        let clean = selectedDateIso.trimmingCharacters(in: .whitespacesAndNewlines)
        let valid = LeaveContract.isValidIsoDate(clean) ? clean : resolvedTodayIso
        if !allowFutureDates && valid > resolvedTodayIso {
            return resolvedTodayIso
        }
        return valid
    }

    private var selectedDate: Date {
        parseIso(effectiveSelectedDateIso)
    }

    private var monthYearLabel: String {
        let cal = Self.vietnamCalendar
        let comps = cal.dateComponents([.month, .year], from: selectedDate)
        let m = comps.month ?? 1
        let y = comps.year ?? 2026
        return "Tháng \(m), \(y)"
    }

    public struct WeekDayCell: Identifiable, Equatable, Sendable {
        public let id: String // ISO date YYYY-MM-DD
        public let weekdayShort: String
        public let dayNumber: Int
        public let isToday: Bool
        public let isSelected: Bool
        public let isDisabled: Bool

        public init(
            id: String,
            weekdayShort: String,
            dayNumber: Int,
            isToday: Bool,
            isSelected: Bool,
            isDisabled: Bool
        ) {
            self.id = id
            self.weekdayShort = weekdayShort
            self.dayNumber = dayNumber
            self.isToday = isToday
            self.isSelected = isSelected
            self.isDisabled = isDisabled
        }
    }

    public static func resolveWindowEndDateIso(
        selectedDateIso: String,
        todayDateIso: String = LeaveContract.todayVietnamIsoDate(),
        allowFutureDates: Bool = false,
        currentWindowEndIso: String? = nil
    ) -> String {
        let cal = vietnamCalendar
        let todayIso = resolveTodayIso(todayDateIso)
        let todayDate = parseIsoStatic(todayIso)
        let cleanSel = selectedDateIso.trimmingCharacters(in: .whitespacesAndNewlines)
        let validSelIso = LeaveContract.isValidIsoDate(cleanSel) ? cleanSel : todayIso

        if allowFutureDates {
            let selDate = parseIsoStatic(validSelIso)
            let weekday = cal.component(.weekday, from: selDate)
            let offsetToMonday = (weekday == 1) ? -6 : (2 - weekday)
            let monday = cal.date(byAdding: .day, value: offsetToMonday, to: selDate) ?? selDate
            let sunday = cal.date(byAdding: .day, value: 6, to: monday) ?? selDate
            return formatIsoStatic(sunday)
        }

        let clampedSelIso = min(validSelIso, todayIso)
        let selDate = parseIsoStatic(clampedSelIso)

        if let rawCurEnd = currentWindowEndIso?.trimmingCharacters(in: .whitespacesAndNewlines),
           LeaveContract.isValidIsoDate(rawCurEnd) {
            let clampedCurEndIso = min(rawCurEnd, todayIso)
            let curEndDate = parseIsoStatic(clampedCurEndIso)
            let curStartDate = cal.date(byAdding: .day, value: -6, to: curEndDate) ?? curEndDate
            let curStartIso = formatIsoStatic(curStartDate)
            if clampedSelIso >= curStartIso && clampedSelIso <= clampedCurEndIso {
                return clampedCurEndIso
            }
        }

        let todayWindowStartDate = cal.date(byAdding: .day, value: -6, to: todayDate) ?? todayDate
        let todayWindowStartIso = formatIsoStatic(todayWindowStartDate)
        if clampedSelIso >= todayWindowStartIso {
            return todayIso
        }

        let centeredEnd = cal.date(byAdding: .day, value: 3, to: selDate) ?? selDate
        let centeredEndIso = formatIsoStatic(centeredEnd)
        return min(todayIso, centeredEndIso)
    }

    public static func computeWeekDays(
        selectedDateIso: String,
        todayDateIso: String = LeaveContract.todayVietnamIsoDate(),
        allowFutureDates: Bool = false,
        currentWindowEndIso: String? = nil
    ) -> [WeekDayCell] {
        let cal = vietnamCalendar
        let todayIso = resolveTodayIso(todayDateIso)
        let cleanSel = selectedDateIso.trimmingCharacters(in: .whitespacesAndNewlines)
        let validSelIso = LeaveContract.isValidIsoDate(cleanSel) ? cleanSel : todayIso
        let effectiveSelIso = (!allowFutureDates && validSelIso > todayIso) ? todayIso : validSelIso

        let windowEndIso = resolveWindowEndDateIso(
            selectedDateIso: effectiveSelIso,
            todayDateIso: todayIso,
            allowFutureDates: allowFutureDates,
            currentWindowEndIso: currentWindowEndIso
        )
        let windowEndDate = parseIsoStatic(windowEndIso)
        let windowStartDate = cal.date(byAdding: .day, value: -6, to: windowEndDate) ?? windowEndDate

        return (0..<7).map { idx in
            let d = cal.date(byAdding: .day, value: idx, to: windowStartDate) ?? windowEndDate
            let iso = formatIsoStatic(d)
            let dayNum = cal.component(.day, from: d)
            let weekdayLabel = weekdayShortLabel(for: d, calendar: cal)
            let disabled = !allowFutureDates && iso > todayIso
            return WeekDayCell(
                id: iso,
                weekdayShort: weekdayLabel,
                dayNumber: dayNum,
                isToday: iso == todayIso,
                isSelected: iso == effectiveSelIso,
                isDisabled: disabled
            )
        }
    }

    private var weekDays: [WeekDayCell] {
        Self.computeWeekDays(
            selectedDateIso: selectedDateIso,
            todayDateIso: resolvedTodayIso,
            allowFutureDates: allowFutureDates,
            currentWindowEndIso: customWindowEndIso
        )
    }

    private var currentWindowEndIso: String {
        Self.resolveWindowEndDateIso(
            selectedDateIso: selectedDateIso,
            todayDateIso: resolvedTodayIso,
            allowFutureDates: allowFutureDates,
            currentWindowEndIso: customWindowEndIso
        )
    }

    public var canAdvanceWeek: Bool {
        if allowFutureDates { return true }
        return currentWindowEndIso < resolvedTodayIso
    }

    private func shiftDays(_ delta: Int) {
        let cal = Self.vietnamCalendar
        let todayIso = resolvedTodayIso
        if !allowFutureDates {
            let winEndDate = parseIso(currentWindowEndIso)
            if let shiftedWinEnd = cal.date(byAdding: .day, value: delta, to: winEndDate) {
                let rawWinEndIso = formatIso(shiftedWinEnd)
                customWindowEndIso = min(todayIso, rawWinEndIso)
            }
        }
        guard let shifted = cal.date(byAdding: .day, value: delta, to: selectedDate) else { return }
        var targetIso = formatIso(shifted)
        if !allowFutureDates && targetIso > todayIso {
            targetIso = todayIso
        }
        guard targetIso != effectiveSelectedDateIso else { return }
        HapticsManager.selection()
        onDateSelected(targetIso)
    }

    public var body: some View {
        VStack(spacing: 8) {
            // Top Row: `<` | Month/Year Picker Button | "Hôm nay" chip | `>`
            HStack(spacing: 8) {
                Button {
                    shiftDays(-7)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(SemanticColors.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(SemanticColors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .accessibilityLabel("Tuần trước")

                Button {
                    HapticsManager.selection()
                    pickerDate = selectedDate
                    showCalendarSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(theme.primary)
                        Text(monthYearLabel)
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundColor(SemanticColors.textPrimary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(SemanticColors.textMuted)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .background(SemanticColors.surfaceMuted.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())

                Spacer(minLength: 4)

                if effectiveSelectedDateIso != resolvedTodayIso {
                    Button {
                        HapticsManager.selection()
                        customWindowEndIso = resolvedTodayIso
                        onDateSelected(resolvedTodayIso)
                    } label: {
                        Text("Hôm nay")
                            .font(.caption.weight(.bold))
                            .foregroundColor(theme.primary)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 30)
                            .background(theme.primaryLight)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(HrpPressableButtonStyle())
                }

                Button {
                    shiftDays(7)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(canAdvanceWeek ? SemanticColors.textPrimary : SemanticColors.textMuted.opacity(0.45))
                        .frame(width: 34, height: 34)
                        .background(SemanticColors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusXS, style: .continuous))
                }
                .buttonStyle(HrpPressableButtonStyle())
                .disabled(!canAdvanceWeek)
                .accessibilityLabel("Tuần sau")
            }

            // Bottom Row: 7-day strip (T2..CN)
            HStack(spacing: 6) {
                ForEach(weekDays) { cell in
                    Button {
                        guard !cell.isDisabled, cell.id != selectedDateIso else { return }
                        HapticsManager.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            onDateSelected(cell.id)
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Text(cell.weekdayShort)
                                .font(.system(size: 10, weight: cell.isSelected ? .bold : .semibold))
                                .foregroundColor(
                                    cell.isSelected
                                        ? Color.white.opacity(0.9)
                                        : (cell.isDisabled ? SemanticColors.textMuted.opacity(0.45) : SemanticColors.textSecondary)
                                )
                            Text("\(cell.dayNumber)")
                                .font(.system(size: 14, weight: cell.isSelected ? .heavy : .semibold))
                                .monospacedDigit()
                                .foregroundColor(
                                    cell.isSelected
                                        ? .white
                                        : (cell.isDisabled ? SemanticColors.textMuted.opacity(0.45) : (cell.isToday ? theme.primary : SemanticColors.textPrimary))
                                )
                            Circle()
                                .fill(cell.isSelected ? Color.white : (cell.isToday ? theme.primary : Color.clear))
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if cell.isSelected {
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .fill(theme.primary)
                                    .matchedGeometryEffect(id: "hrp_date_nav_active_pill", in: dateStripNamespace)
                                    .shadow(color: theme.primary.opacity(0.22), radius: 5, x: 0, y: 2)
                            } else {
                                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                                    .fill(cell.isToday ? theme.primaryLight.opacity(0.6) : SemanticColors.surfaceMuted.opacity(0.55))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(cell.isDisabled)
                }
            }
        }
        .padding(10)
        .hrpCardSurface(cornerRadius: HrpDesignTokens.radiusCard)
        .sheet(isPresented: $showCalendarSheet) {
            NavigationStack {
                VStack(spacing: 16) {
                    if allowFutureDates {
                        DatePicker(
                            "Chọn ngày",
                            selection: $pickerDate,
                            displayedComponents: [.date]
                        )
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "vi_VN"))
                        .environment(\.calendar, Self.vietnamCalendar)
                        .tint(theme.primary)
                        .padding(.horizontal, 12)
                    } else {
                        DatePicker(
                            "Chọn ngày",
                            selection: $pickerDate,
                            in: ...parseIso(resolvedTodayIso),
                            displayedComponents: [.date]
                        )
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "vi_VN"))
                        .environment(\.calendar, Self.vietnamCalendar)
                        .tint(theme.primary)
                        .padding(.horizontal, 12)
                    }

                    HStack(spacing: 10) {
                        Button {
                            HapticsManager.selection()
                            showCalendarSheet = false
                            customWindowEndIso = resolvedTodayIso
                            onDateSelected(resolvedTodayIso)
                        } label: {
                            Text("Về hôm nay")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.primary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(theme.primaryLight)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())

                        Button {
                            HapticsManager.selection()
                            let chosenIso = formatIso(pickerDate)
                            let clampedIso = (!allowFutureDates && chosenIso > resolvedTodayIso) ? resolvedTodayIso : chosenIso
                            showCalendarSheet = false
                            customWindowEndIso = nil
                            if clampedIso != effectiveSelectedDateIso {
                                onDateSelected(clampedIso)
                            }
                        } label: {
                            Text("Áp dụng")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(theme.primary)
                                .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
                        }
                        .buttonStyle(HrpPressableButtonStyle())
                    }
                    .padding(.horizontal, 16)

                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
                .navigationTitle("Chọn ngày xem dữ liệu")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") {
                            showCalendarSheet = false
                        }
                    }
                }
            }
            .hrpSheetPresentation(detents: [.medium, .large])
        }
    }
}

public struct HrpLoadMoreButton: View {
    public let title: String
    public let loadedCount: Int?
    public let totalCount: Int?
    public let isLoading: Bool
    public let theme: MiniBiThemePalette
    public let action: () -> Void

    public init(
        title: String = "Tải thêm",
        loadedCount: Int? = nil,
        totalCount: Int? = nil,
        isLoading: Bool = false,
        theme: MiniBiThemePalette,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.loadedCount = loadedCount
        self.totalCount = totalCount
        self.isLoading = isLoading
        self.theme = theme
        self.action = action
    }

    private var resolvedLabel: String {
        if let loaded = loadedCount, let total = totalCount, total > loaded {
            return "\(title) (đang hiện \(loaded) / \(total))"
        }
        return title
    }

    public var body: some View {
        Button {
            guard !isLoading else { return }
            HapticsManager.lightImpact()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.85)
                        .tint(theme.primary)
                    Text("Đang tải thêm…")
                        .font(.subheadline.weight(.semibold))
                } else {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 14, weight: .semibold))
                    Text(resolvedLabel)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .foregroundColor(theme.primary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HrpDesignTokens.radiusMD, style: .continuous)
                    .stroke(theme.primary.opacity(0.38), lineWidth: 0.9)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HrpPressableButtonStyle())
        .disabled(isLoading)
    }
}

public struct HrpSegmentedBar: View {
    public let activeCount: Int
    public let inactiveCount: Int
    public let otherCount: Int
    public let height: CGFloat

    public init(
        activeCount: Int,
        inactiveCount: Int,
        otherCount: Int = 0,
        height: CGFloat = 6
    ) {
        self.activeCount = max(0, activeCount)
        self.inactiveCount = max(0, inactiveCount)
        self.otherCount = max(0, otherCount)
        self.height = height
    }

    public var body: some View {
        let total = max(1, activeCount + inactiveCount + otherCount)
        GeometryReader { geo in
            let w = geo.size.width
            let activeWidth = w * CGFloat(activeCount) / CGFloat(total)
            let inactiveWidth = w * CGFloat(inactiveCount) / CGFloat(total)
            let otherWidth = max(0, w - activeWidth - inactiveWidth)

            HStack(spacing: 0) {
                if activeCount + inactiveCount + otherCount == 0 {
                    Rectangle()
                        .fill(SemanticColors.borderSubtle.opacity(0.6))
                        .frame(width: w, height: height)
                } else {
                    if activeCount > 0 {
                        Rectangle()
                            .fill(SemanticColors.successText)
                            .frame(width: activeWidth, height: height)
                    }
                    if inactiveCount > 0 {
                        Rectangle()
                            .fill(SemanticColors.dangerText.opacity(0.85))
                            .frame(width: inactiveWidth, height: height)
                    }
                    if otherCount > 0 {
                        Rectangle()
                            .fill(SemanticColors.warningText)
                            .frame(width: otherWidth, height: height)
                    }
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
    }
}

public struct HrpInitialsAvatar: View {
    public let fullName: String
    public let tint: Color
    public let size: CGFloat

    public init(fullName: String, tint: Color, size: CGFloat = 40) {
        self.fullName = fullName
        self.tint = tint
        self.size = size
    }

    public static func extractInitials(from rawName: String) -> String {
        let words = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return "NL" }
        if words.count == 1 {
            return String(words[0].prefix(2)).uppercased()
        }
        let firstChar = words.first?.first.map { String($0) } ?? ""
        let lastChar = words.last?.first.map { String($0) } ?? ""
        return (firstChar + lastChar).uppercased()
    }

    public var body: some View {
        let initials = Self.extractInitials(from: fullName)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(tint.opacity(0.14))
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .stroke(tint.opacity(0.26), lineWidth: 0.8)
            Text(initials)
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundColor(tint)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Single Source of Truth Date Formatting (`dd/MM/yyyy`, Asia/Ho_Chi_Minh)

public enum HrpDateFormatting {
    public static let vietnamTimeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        ?? TimeZone(secondsFromGMT: 7 * 3600)!

    private static let lock = NSLock()

    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = vietnamTimeZone
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let displayDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = vietnamTimeZone
        f.dateFormat = "dd/MM/yyyy"
        return f
    }()

    private static let displayDateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = vietnamTimeZone
        f.dateFormat = "HH:mm dd/MM/yyyy"
        return f
    }()

    private static let iso8601FractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let iso8601StandardFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Converts `YYYY-MM-DD` or ISO-8601 timestamp -> `dd/MM/yyyy` in `Asia/Ho_Chi_Minh`.
    public static func isoToDisplay(_ raw: String?, placeholder: String = "") -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return placeholder }

        // Bare ISO date `YYYY-MM-DD` — preserve exact calendar day without timezone shift.
        if trimmed.count == 10, trimmed.contains("-") {
            let parts = trimmed.split(separator: "-")
            if parts.count == 3, parts[0].count == 4 {
                let d = String(parts[2]).count == 1 ? "0\(parts[2])" : String(parts[2])
                let m = String(parts[1]).count == 1 ? "0\(parts[1])" : String(parts[1])
                return "\(d)/\(m)/\(parts[0])"
            }
        }

        // Full ISO-8601 timestamp -> convert to Asia/Ho_Chi_Minh calendar date.
        if trimmed.contains("T") {
            lock.lock()
            let parsed = iso8601FractionalFormatter.date(from: trimmed)
                ?? iso8601StandardFormatter.date(from: trimmed)
            let formatted = parsed.map { displayDateFormatter.string(from: $0) }
            lock.unlock()
            if let formatted { return formatted }
        }

        // Prefix YYYY-MM-DD fallback (e.g. `YYYY-MM-DD HH:mm:ss` without TZ)
        let prefix10 = String(trimmed.prefix(10))
        if prefix10.contains("-") {
            let parts = prefix10.split(separator: "-")
            if parts.count == 3, parts[0].count == 4 {
                let d = String(parts[2]).count == 1 ? "0\(parts[2])" : String(parts[2])
                let m = String(parts[1]).count == 1 ? "0\(parts[1])" : String(parts[1])
                return "\(d)/\(m)/\(parts[0])"
            }
        }

        // Already `dd/MM/yyyy`
        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/")
            if parts.count == 3, parts[2].count == 4 {
                let d = String(parts[0]).count == 1 ? "0\(parts[0])" : String(parts[0])
                let m = String(parts[1]).count == 1 ? "0\(parts[1])" : String(parts[1])
                return "\(d)/\(m)/\(parts[2])"
            }
        }

        return trimmed
    }

    /// Converts ISO-8601 timestamp -> `HH:mm dd/MM/yyyy` in `Asia/Ho_Chi_Minh` (falls back to `dd/MM/yyyy` for date-only strings).
    public static func isoToDisplayDateTime(_ raw: String?, placeholder: String = "") -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return placeholder }
        if trimmed.contains("T") {
            lock.lock()
            let parsed = iso8601FractionalFormatter.date(from: trimmed)
                ?? iso8601StandardFormatter.date(from: trimmed)
            let formatted = parsed.map { displayDateTimeFormatter.string(from: $0) }
            lock.unlock()
            if let formatted { return formatted }
        }
        return isoToDisplay(trimmed, placeholder: placeholder)
    }

    /// Converts `Date` -> `YYYY-MM-DD` in `Asia/Ho_Chi_Minh`.
    public static func dateToIso(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return isoDateFormatter.string(from: date)
    }

    /// Converts `Date` -> `dd/MM/yyyy` in `Asia/Ho_Chi_Minh`.
    public static func dateToDisplay(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return displayDateFormatter.string(from: date)
    }

    /// Converts `dd/MM/yyyy` or `YYYY-MM-DD` -> `YYYY-MM-DD`.
    public static func displayToIso(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/")
            if parts.count == 3, parts[2].count == 4 {
                let d = String(parts[0]).count == 1 ? "0\(parts[0])" : String(parts[0])
                let m = String(parts[1]).count == 1 ? "0\(parts[1])" : String(parts[1])
                return "\(parts[2])-\(m)-\(d)"
            }
        }
        let prefix10 = String(trimmed.prefix(10))
        if prefix10.contains("-") {
            let parts = prefix10.split(separator: "-")
            if parts.count == 3, parts[0].count == 4 {
                return prefix10
            }
        }
        return trimmed
    }
}

// MARK: - Consistent Worker Employment & Intake Confirmation Badge Styling

public struct HrpStatusBadgeStyle: Equatable, Sendable {
    public let label: String
    public let textColor: Color
    public let backgroundColor: Color
    public let borderColor: Color

    public init(label: String, textColor: Color, backgroundColor: Color, borderColor: Color) {
        self.label = label
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.borderColor = borderColor
    }
}

public enum HrpWorkerStatusStyle {
    /// Employment status badge (`ON` "Đang làm" green, `UNCONFIRMED` "Đang chờ việc" blue, `OFF` "Đã nghỉ" gray).
    public static func employment(_ rawStatus: String?) -> HrpStatusBadgeStyle {
        let normalized = (rawStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch normalized {
        case "OFF", "ĐÃ NGHỈ", "NGHỈ VIỆC":
            return HrpStatusBadgeStyle(
                label: "Đã nghỉ",
                textColor: SemanticColors.textSecondary,
                backgroundColor: SemanticColors.surfaceMuted,
                borderColor: SemanticColors.borderSubtle
            )
        case "UNCONFIRMED", "ĐANG CHỜ VIỆC", "CHƯA XÁC NHẬN", "CHỜ VIỆC":
            return HrpStatusBadgeStyle(
                label: "Đang chờ việc",
                textColor: SemanticColors.infoText,
                backgroundColor: SemanticColors.infoBg,
                borderColor: SemanticColors.infoBorder
            )
        default:
            return HrpStatusBadgeStyle(
                label: "Đang làm",
                textColor: SemanticColors.successText,
                backgroundColor: SemanticColors.successBg,
                borderColor: SemanticColors.successBorder
            )
        }
    }

    /// Intake confirmation status badge (`PENDING` "Chờ xác nhận" amber, `CONFIRMED` "Đã xác nhận" green).
    public static func confirmation(_ rawStatus: String?) -> HrpStatusBadgeStyle? {
        let normalized = (rawStatus ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch normalized {
        case "PENDING":
            return HrpStatusBadgeStyle(
                label: "Chờ xác nhận",
                textColor: SemanticColors.warningText,
                backgroundColor: SemanticColors.warningBg,
                borderColor: SemanticColors.warningBorder
            )
        case "CONFIRMED":
            return HrpStatusBadgeStyle(
                label: "Đã xác nhận",
                textColor: SemanticColors.successText,
                backgroundColor: SemanticColors.successBg,
                borderColor: SemanticColors.successBorder
            )
        default:
            return nil
        }
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - Visual Calm Reusable UI Components (v1.1.7)

public struct HrpUnderlineTabs<Item: Identifiable & Hashable>: View {
    public let items: [Item]
    @Binding public var selection: Item
    public let title: (Item) -> String
    public let badgeCount: ((Item) -> Int?)?
    public let accentColor: Color
    public let scrollable: Bool
    public let accessibilityIdPrefix: String?
    public let onSelect: ((Item) -> Void)?

    @Namespace private var indicatorNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        items: [Item],
        selection: Binding<Item>,
        title: @escaping (Item) -> String,
        badgeCount: ((Item) -> Int?)? = nil,
        accentColor: Color = Color(hex: 0xEA580C),
        scrollable: Bool = false,
        accessibilityIdPrefix: String? = nil,
        onSelect: ((Item) -> Void)? = nil
    ) {
        self.items = items
        self._selection = selection
        self.title = title
        self.badgeCount = badgeCount
        self.accentColor = accentColor
        self.scrollable = scrollable
        self.accessibilityIdPrefix = accessibilityIdPrefix
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(spacing: 0) {
            if scrollable {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(items) { item in
                            tabButton(for: item, equalWidth: false)
                        }
                    }
                    .padding(.horizontal, 12)
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        tabButton(for: item, equalWidth: true)
                    }
                }
                .padding(.horizontal, 8)
            }

            Rectangle()
                .fill(SemanticColors.cardHairline)
                .frame(height: 0.5)
        }
        .background(Color.white)
    }

    @ViewBuilder
    private func tabButton(for item: Item, equalWidth: Bool) -> some View {
        let isSelected = selection == item
        let count = badgeCount?(item)
        let btn = Button {
            if selection != item {
                HapticsManager.selection()
                withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.25, dampingFraction: 0.82)) {
                    selection = item
                }
            }
            onSelect?(item)
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text(title(item))
                        .font(.subheadline.weight(isSelected ? .bold : .medium))
                        .foregroundColor(isSelected ? accentColor : SemanticColors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    if let count, count > 0 {
                        Text(count > 99 ? "99+" : "\(count)")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(isSelected ? SemanticColors.chipSelectedBg : SemanticColors.chipIdleBg)
                            .foregroundColor(isSelected ? SemanticColors.chipSelectedText : SemanticColors.textSecondary)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, equalWidth ? 6 : 12)
                .frame(minHeight: 42)
                .frame(maxWidth: equalWidth ? .infinity : nil)

                ZStack {
                    Color.clear.frame(height: 2.5)
                    if isSelected {
                        RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                            .fill(accentColor)
                            .frame(height: 2.5)
                            .padding(.horizontal, equalWidth ? 8 : 6)
                            .matchedGeometryEffect(id: "hrp_underline_tab_indicator", in: indicatorNamespace)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        if let prefix = accessibilityIdPrefix {
            btn.accessibilityIdentifier("\(prefix)_\(item.id)")
        } else {
            btn
        }
    }
}

public struct HrpTonalChip: View {
    public let title: String
    public let isSelected: Bool
    public let systemImage: String?
    public let badgeCount: Int?
    public let accessibilityId: String?
    public let action: () -> Void

    public init(
        title: String,
        isSelected: Bool,
        systemImage: String? = nil,
        badgeCount: Int? = nil,
        accessibilityId: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isSelected = isSelected
        self.systemImage = systemImage
        self.badgeCount = badgeCount
        self.accessibilityId = accessibilityId
        self.action = action
    }

    public var body: some View {
        let button = Button {
            HapticsManager.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                if let systemImage, !systemImage.isEmpty {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                if let badgeCount, badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(
                                isSelected
                                    ? SemanticColors.chipSelectedBorder.opacity(0.45)
                                    : Color.white.opacity(0.85)
                            )
                        )
                }
            }
            .foregroundColor(isSelected ? SemanticColors.chipSelectedText : SemanticColors.chipIdleText)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 34)
            .background(
                Capsule()
                    .fill(isSelected ? SemanticColors.chipSelectedBg : SemanticColors.chipIdleBg)
            )
            .overlay(
                Capsule()
                    .stroke(isSelected ? SemanticColors.chipSelectedBorder : Color.clear, lineWidth: isSelected ? 1 : 0)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.96))

        if let accessibilityId, !accessibilityId.isEmpty {
            button.accessibilityIdentifier(accessibilityId)
        } else {
            button
        }
    }
}

public struct HrpCompactFab: View {
    public let title: String
    public let systemImage: String
    public let backgroundColor: Color
    public let accessibilityId: String?
    public let action: () -> Void

    public init(
        title: String,
        systemImage: String = "plus",
        backgroundColor: Color = Color(hex: 0xEA580C),
        accessibilityId: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.backgroundColor = backgroundColor
        self.accessibilityId = accessibilityId
        self.action = action
    }

    public var body: some View {
        let button = Button {
            HapticsManager.lightImpact()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(height: 44)
            .background(Capsule().fill(backgroundColor))
            .shadow(color: backgroundColor.opacity(0.28), radius: 8, x: 0, y: 4)
            .contentShape(Capsule())
        }
        .buttonStyle(HrpPressableButtonStyle(scaleAmount: 0.96))

        if let accessibilityId, !accessibilityId.isEmpty {
            button.accessibilityIdentifier(accessibilityId)
        } else {
            button
        }
    }
}

public struct HrpSafariSheet: UIViewControllerRepresentable {
    public let url: URL
    public let preferredControlTintColor: UIColor

    public init(
        url: URL,
        preferredControlTintColor: UIColor = UIColor(red: 234.0 / 255.0, green: 88.0 / 255.0, blue: 12.0 / 255.0, alpha: 1.0)
    ) {
        self.url = url
        self.preferredControlTintColor = preferredControlTintColor
    }

    public static func isSupportedWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines),
              !host.isEmpty else {
            return false
        }
        return true
    }

    public static func validatedWebURL(_ raw: String?) -> URL? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              let parsed = URL(string: trimmed),
              isSupportedWebURL(parsed) else {
            return nil
        }
        return parsed
    }

    public func makeUIViewController(context: Context) -> UIViewController {
        guard Self.isSupportedWebURL(url) else {
            return UIHostingController(
                rootView: VStack(spacing: 12) {
                    Image(systemName: "link.badge.plus")
                        .font(.title2)
                        .foregroundColor(SemanticColors.textMuted)
                    Text("Liên kết không hợp lệ hoặc không được hỗ trợ.")
                        .font(.subheadline)
                        .foregroundColor(SemanticColors.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
            )
        }
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        config.barCollapsingEnabled = true
        let safari = SFSafariViewController(url: url, configuration: config)
        safari.preferredControlTintColor = preferredControlTintColor
        safari.dismissButtonStyle = .close
        return safari
    }

    public func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

public struct HrpFlowLayout: Layout {
    public var spacing: CGFloat
    public var rowSpacing: CGFloat

    public init(spacing: CGFloat = 8, rowSpacing: CGFloat = 8) {
        self.spacing = spacing
        self.rowSpacing = rowSpacing
    }

    private struct Placement {
        let index: Int
        let origin: CGPoint
        let size: CGSize
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        computeLayout(maxWidth: proposal.width ?? .infinity, subviews: subviews).size
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = computeLayout(maxWidth: bounds.width, subviews: subviews)
        for placement in result.placements {
            let point = CGPoint(
                x: bounds.minX + placement.origin.x,
                y: bounds.minY + placement.origin.y
            )
            subviews[placement.index].place(
                at: point,
                anchor: .topLeading,
                proposal: ProposedViewSize(placement.size)
            )
        }
    }

    private func computeLayout(maxWidth: CGFloat, subviews: Subviews) -> (size: CGSize, placements: [Placement]) {
        guard !subviews.isEmpty else { return (.zero, []) }
        let isBounded = maxWidth.isFinite && maxWidth > 0
        let childProposal = ProposedViewSize(width: isBounded ? maxWidth : nil, height: nil)

        var placements: [Placement] = []
        placements.reserveCapacity(subviews.count)

        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(childProposal)
            if x > 0 && isBounded && (x + size.width > maxWidth) {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            placements.append(Placement(index: index, origin: CGPoint(x: x, y: y), size: size))
            x += size.width
            maxUsedWidth = max(maxUsedWidth, x)
            x += spacing
            rowHeight = max(rowHeight, size.height)
        }

        let totalHeight = y + rowHeight
        let totalWidth = isBounded ? maxWidth : maxUsedWidth
        return (CGSize(width: totalWidth, height: totalHeight), placements)
    }
}
