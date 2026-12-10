package eg.edmn.azmn.core.design

/**
 * The floating bar's hide-on-scroll rule, in one place so it can be tested without a view.
 *
 * `packages/edmn_design/lib/src/components/floating_nav.dart:166-240` (`EdmnFloatingNavShell`): only vertical travel
 * counts, the bar hides after 48 of accumulated downward travel and comes back after 24 upward, a change of direction
 * starts the count again, and the bar is always shown at the top of the scroll and on a tab change.
 */
class AzmnNavBarScroll {
    var accumulated: Float = 0f
        private set
    var hidden: Boolean = false
        private set

    /** One scroll delta. Horizontal movement is ignored, as Flutter ignores it. */
    fun scroll(delta: Float, vertical: Boolean = true) {
        if (!vertical || delta == 0f) return
        if (accumulated != 0f && (delta < 0f) != (accumulated < 0f)) {
            accumulated = 0f
        }
        accumulated += delta
        if (accumulated > HIDE_AFTER) {
            hidden = true
        } else if (accumulated < -SHOW_AFTER) {
            hidden = false
        }
    }

    /** The scroll stopped: at the top the bar is always shown. */
    fun end(pixels: Float, minExtent: Float) {
        if (pixels > minExtent) return
        show()
    }

    /** A tab change always shows the bar. */
    fun tabChanged() {
        show()
    }

    /** Shows the bar and starts the count again. */
    fun show() {
        hidden = false
        accumulated = 0f
    }

    companion object {
        /** Downward travel that hides the bar. */
        const val HIDE_AFTER: Float = 48f
        /** Upward travel that brings it back. */
        const val SHOW_AFTER: Float = 24f
    }
}
