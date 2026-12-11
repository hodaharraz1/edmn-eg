import AzmnCore
import SwiftUI
import UIKit

/// The floating bar's hidden state: the shell feeds it, the bar draws it.
@MainActor
final class AzmnNavBarScrollModel: ObservableObject {
    @Published private(set) var hidden = false
    private var rule = AzmnNavBarScroll()

    /// One scroll delta, in points, positive when the page moves down.
    func scrolled(by delta: CGFloat) {
        rule.scroll(delta: delta)
        publish()
    }

    /// The scroll reached its top edge: `pixels <= minScrollExtent` in Flutter.
    func topReached() {
        rule.topReached()
        publish()
    }

    /// The tab changed: the bar always comes back.
    func tabChanged() {
        rule.tabChanged()
        publish()
    }

    private func publish() {
        if hidden != rule.hidden { hidden = rule.hidden }
    }
}

/// Feeds `AzmnNavBarScrollModel` from the scroll views on screen.
///
/// Flutter listens above the whole tab body (`floating_nav.dart:166-240`): a `NotificationListener<ScrollNotification>`
/// wraps the branch navigator, so every scroll view under it drives the bar, pushed screens included. SwiftUI has no
/// scroll notification before iOS 18, so this reads the offsets of the scroll views in the window instead. That is the
/// same coverage, and no screen has to know the bar exists.
///
/// Only the vertical offset is read. A horizontal rail never moves its own vertical offset, so a carousel cannot hide the
/// bar, which is Flutter's `axis == Axis.vertical` filter without a special case for it.
struct AzmnNavBarScrollReader: UIViewRepresentable {
    let model: AzmnNavBarScrollModel

    func makeUIView(context: Context) -> AzmnNavBarScrollHost {
        let view = AzmnNavBarScrollHost()
        // The view draws nothing and takes no touches; it only needs a window to look in.
        view.isUserInteractionEnabled = false
        view.onWindow = { [weak coordinator = context.coordinator] in coordinator?.start() }
        context.coordinator.host = view
        return view
    }

    func updateUIView(_ uiView: AzmnNavBarScrollHost, context: Context) {
        context.coordinator.refresh()
    }

    static func dismantleUIView(_ uiView: AzmnNavBarScrollHost, coordinator: Coordinator) {
        coordinator.stop()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    /// A zero-size view whose only job is to hand the coordinator a window to look in.
    final class AzmnNavBarScrollHost: UIView {
        var onWindow: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindow?()
        }
    }

    /// Watches the vertical offset of every scroll view in the window.
    ///
    /// A pushed screen brings new scroll views and SwiftUI reports nothing when they appear, so the window is looked over
    /// once a second; the walk is a few hundred views and costs nothing measurable. A scroll view that leaves the window
    /// stops being watched, and its first offset after it appears is only a starting point, never a delta.
    @MainActor
    final class Coordinator {
        private let model: AzmnNavBarScrollModel
        weak var host: UIView?
        private var watches: [ObjectIdentifier: Watch] = [:]
        private var timer: Timer?

        init(model: AzmnNavBarScrollModel) {
            self.model = model
        }

        func start() {
            refresh()
            guard timer == nil else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.refresh() }
            }
        }

        func stop() {
            timer?.invalidate()
            timer = nil
            for watch in watches.values { watch.observation?.invalidate() }
            watches.removeAll()
        }

        func refresh() {
            guard let window = host?.window else { return }
            var scrollViews: [UIScrollView] = []
            collect(window, into: &scrollViews)
            let present = Set(scrollViews.map { ObjectIdentifier($0) })
            let gone = watches.keys.filter { !present.contains($0) }
            for key in gone {
                watches[key]?.observation?.invalidate()
                watches.removeValue(forKey: key)
            }
            for scrollView in scrollViews where watches[ObjectIdentifier(scrollView)] == nil {
                attach(scrollView)
            }
        }

        private func collect(_ view: UIView, into out: inout [UIScrollView]) {
            if let scrollView = view as? UIScrollView { out.append(scrollView) }
            for subview in view.subviews { collect(subview, into: &out) }
        }

        private func attach(_ scrollView: UIScrollView) {
            let watch = Watch(offset: scrollView.contentOffset.y)
            watch.observation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { _ = self?.moved(view) }
            }
            watches[ObjectIdentifier(scrollView)] = watch
        }

        private func moved(_ scrollView: UIScrollView) {
            guard let watch = watches[ObjectIdentifier(scrollView)] else { return }
            let offset = scrollView.contentOffset.y
            let delta = offset - watch.offset
            watch.offset = offset
            guard delta.isFinite, delta != 0 else { return }
            model.scrolled(by: delta)
            // Flutter shows the bar when the scroll ends at the very top. A scroll's end has no callback here, so the
            // same condition is read on every change: the bar comes back as soon as the top is reached.
            if offset <= -scrollView.adjustedContentInset.top {
                model.topReached()
            }
        }

        /// The last offset seen for one scroll view, so the next reading can be turned into a delta.
        final class Watch {
            var offset: CGFloat
            var observation: NSKeyValueObservation?

            init(offset: CGFloat) {
                self.offset = offset
            }
        }
    }
}
