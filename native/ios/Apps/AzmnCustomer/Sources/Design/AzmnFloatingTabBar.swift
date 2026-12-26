import AzmnCore
import SwiftUI
import UIKit

/// The floating navigation bar, drawn to the same numbers as the Flutter one (`EdmnMotionNavigation` in
/// `packages/edmn_design/lib/src/motion/motion_navigation.dart`): a 64pt frosted pill inset by `md` on each side and
/// `sm` above the safe area, a 44pt circle behind the active tab, the icon popping when its tab becomes active, and the
/// circle travelling to the tapped tab with a slight lift and a half turn on the way.
///
/// The values the token file does not carry yet are written here with the Flutter file that owns them, so none of them
/// is invented: the 18 blur, `EdmnShadows.floating` (0x1F0B1340, blur 20, offset 0/6), the 460ms cubic
/// (0.45, 0.05, 0.25, 1) and the 0.22 icon pop over 420ms.
struct AzmnFloatingTabBar: View {
    struct Item: Identifiable {
        let id: Int
        /// The Material codepoints the Flutter tab uses: outlined when inactive, rounded when active.
        let glyph: UInt32
        let activeGlyph: UInt32
        let titleKey: LocalizedStringKey
        var badge: Int = 0
    }

    let items: [Item]
    let selected: Int
    /// The hide-on-scroll state. While it is hidden the bar slides away, fades out and takes no touches, as
    /// `EdmnFloatingNavShell` does in Flutter.
    @ObservedObject var scroll: AzmnNavBarScrollModel
    let onSelect: (Int) -> Void

    /// The bar's own height, before its margins: `EdmnMotionNavigation.barHeight`.
    static let barHeight: CGFloat = 64
    /// What a scrolling screen reserves at the bottom: `clearanceOf` = bar height + `lg`.
    static let clearance: CGFloat = barHeight + AzmnSpacing.lg
    /// How far the bar slides away when it hides: 1.6 times its own height, as Flutter's `AnimatedSlide(Offset(0, 1.6))`.
    /// Flutter's 1.6 covers the bar with its safe-area padding; here the safe area sits outside this view's frame, so the
    /// travel is 1.6 x (64 + 12) = 121.6pt, which still puts the whole 64pt pill off the screen.
    static let slideDistance: CGFloat = 1.6 * (barHeight + AzmnSpacing.sm)
    private static let circle: CGFloat = 44

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var from: Int = 0
    @State private var travel: Double = 1
    @State private var pop: Double = 0
    /// 0 while the bar is shown and 1 while it is hidden, for the slide and the fade.
    @State private var slideProgress: Double = 0
    @State private var fadeProgress: Double = 1

    var body: some View {
        pill
            .offset(y: CGFloat(slideProgress) * Self.slideDistance)
            .opacity(fadeProgress)
            // Flutter's `IgnorePointer(ignoring: !_visible)`: a hidden bar takes no touches.
            .allowsHitTesting(!scroll.hidden)
            .onAppear { followScroll(animated: false) }
            .onChange(of: scroll.hidden) { _, _ in followScroll(animated: !reduceMotion) }
    }

    /// The slide and the fade run together on two different curves, so each carries its own progress and its own
    /// animation: `easeInOutCubic` = cubic(0.645, 0.045, 0.355, 1) for the slide, `easeInOut` = cubic(0.42, 0, 0.58, 1)
    /// for the fade, both over 550ms. Under reduce motion (`MediaQuery.disableAnimationsOf` in Flutter) both jump.
    private func followScroll(animated: Bool) {
        let hidden = scroll.hidden
        guard animated else {
            slideProgress = hidden ? 1 : 0
            fadeProgress = hidden ? 0 : 1
            return
        }
        withAnimation(.timingCurve(0.645, 0.045, 0.355, 1, duration: 0.55)) { slideProgress = hidden ? 1 : 0 }
        withAnimation(.timingCurve(0.42, 0, 0.58, 1, duration: 0.55)) { fadeProgress = hidden ? 0 : 1 }
    }

    private var pill: some View {
        GeometryReader { geometry in
            let inner = max(0, geometry.size.width - 2)
            let slot = items.isEmpty ? 0 : inner / CGFloat(items.count)
            let rtl = layoutDirection == .rightToLeft
            // The circle's place is a function of the SELECTED tab alone. Flutter's `_from`/`_to` are set together in
            // `didUpdateWidget` and its controller always finishes at 1, so its resting place is `centerOf(_to)` too
            // (`motion_navigation.dart:47-61, 113-118`). Driving the offset from `travel` instead meant that any dropped
            // or coalesced animation left the circle sitting on the tab the user had just left, while the icon highlight
            // was already on the new one -- the wrong-tab report from the phone.
            // FIX-TABBAR-RTL-01: the place comes from `AzmnTabBarGeometry` as an offset from the middle of the bar, and the
            // stack below centres its children, so the right-to-left layout cannot move the circle a second time. Before this
            // the index flip and the direction-aware `.topLeading` alignment both moved it, and in Arabic the circle landed
            // on the wrong tab.
            let x = AzmnTabBarGeometry.circleOffsetFromCentre(
                index: Double(selected),
                count: items.count,
                width: geometry.size.width,
                slot: slot,
                inset: 1,
                // SwiftUI already mirrors a horizontal `.offset` in a right-to-left layout, so the offset is worked out
                // in leading-edge terms and the index is NOT flipped here. Flipping it too mirrored the circle twice: in
                // Arabic it sat on the far-left tab (orders) while home, on the right, was the one selected.
                rtl: false
            )
            let lift = sin(travel * .pi)
            // The circle turns against the direction of travel, as the Flutter bar does.
            let direction: Double = ((selected > from) != rtl) ? -1 : 1
            ZStack(alignment: .top) {
                Circle()
                    .fill(AzmnColors.primary)
                    .frame(width: Self.circle, height: Self.circle)
                    .shadow(color: AzmnColors.primary.opacity(0.45), radius: 6, x: 0, y: 4)
                    .scaleEffect(y: 1 + 0.08 * lift, anchor: .center)
                    .rotation3DEffect(
                        .degrees(direction * 180 * travel),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 1.0 / 260.0
                    )
                    .offset(x: x, y: 2)
                    // Flutter's 460ms cubic (0.45, 0.05, 0.25, 1) over the move itself.
                    .animation(
                        reduceMotion ? nil : .timingCurve(0.45, 0.05, 0.25, 1, duration: 0.46),
                        value: selected
                    )
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        tab(item, isSelected: item.id == selected)
                    }
                }
            }
        }
        // Six items no longer fit edge to edge: the capsule's round ends cut the outer labels and the active circle
        // touched the rim. The slots and the circle are laid out inside this margin, the capsule is drawn around it.
        .padding(.horizontal, AzmnSpacing.xs)
        .frame(height: Self.barHeight)
        .background {
            ZStack {
                // `.ultraThinMaterial` is the backdrop blur the Flutter bar gets from BackdropFilter(sigma 18).
                Rectangle().fill(.ultraThinMaterial)
                AzmnColors.surface.opacity(0.82)
            }
        }
        .clipShape(Capsule())
        .overlay(Capsule().stroke(AzmnColors.surface.opacity(0.9), lineWidth: 1))
        // EdmnShadows.floating: 0x1F0B1340, blur 20, offset (0, 6), radius 12 after the sigma conversion.
        .azmnFloatingShadow()
        .padding(.horizontal, AzmnSpacing.md)
        .padding(.bottom, AzmnSpacing.sm)
        .onAppear { from = selected }
        .onChange(of: selected) { old, _ in
            from = old
            guard !reduceMotion else {
                travel = 1
                pop = 0
                return
            }
            travel = 0
            pop = 1
            withAnimation(.timingCurve(0.45, 0.05, 0.25, 1, duration: 0.46)) { travel = 1 }
            withAnimation(.easeOut(duration: 0.21)) { pop = 1 }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 210_000_000)
                withAnimation(.easeIn(duration: 0.21)) { pop = 0 }
            }
        }
    }

    private func tab(_ item: Item, isSelected: Bool) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            onSelect(item.id)
        } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    AzmnIcons.glyph(isSelected ? item.activeGlyph : item.glyph, size: AzmnSizes.icon)
                        .foregroundStyle(isSelected ? AzmnColors.accent : AzmnColors.sunburstText)
                        .frame(width: Self.circle, height: Self.circle)
                        .scaleEffect(1 - 0.22 * sin(pop * .pi))
                    if item.badge > 0 {
                        Text("\(item.badge)")
                            .font(AzmnCairo.caption2(.bold))
                            .foregroundStyle(AzmnColors.onPrimary)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(AzmnColors.brandRed))
                            .offset(x: 2, y: 4)
                    }
                }
                Text(item.titleKey)
                    .font(AzmnCairo.caption(isSelected ? .heavy : .semibold))
                    .foregroundStyle(AzmnColors.sunburstText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // Flutter lays the label on a 12 x 1.3 = 15.6pt line, so icon + gap + label is 62 of the 64pt bar
                    // (`motion_navigation.dart:74-79`). Cairo's own line is about 22pt, which pushed the column to ~68pt
                    // and the capsule cut the bottom off every label. The line keeps Flutter's height; the glyphs are
                    // drawn at their natural size and are not clipped.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: 16)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(item.titleKey))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        // UI tests find a tab by its place, whatever the language.
        .accessibilityIdentifier("tab.\(item.id)")
    }
}
