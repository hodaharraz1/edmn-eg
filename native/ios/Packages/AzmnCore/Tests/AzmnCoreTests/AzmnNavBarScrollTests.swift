import Testing
@testable import AzmnCore

/// The floating bar's hide-on-scroll rule, checked against the numbers in
/// `packages/edmn_design/lib/src/components/floating_nav.dart:166-240`.

@Test func navBarHidesAfterFortyEightDownward() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 30)
    #expect(state.hidden == false)
    state.scroll(delta: 30)
    #expect(state.hidden == true)
}

@Test func navBarComesBackAfterTwentyFourUpward() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 30)
    state.scroll(delta: 30)
    #expect(state.hidden == true)
    state.scroll(delta: -10)
    #expect(state.hidden == true)
    state.scroll(delta: -20)
    #expect(state.hidden == false)
}

@Test func navBarStartsTheCountAgainWhenTheDirectionChanges() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 40)
    // 40 down, then 20 up: the count restarts, so 20 upward is not enough to show.
    state.scroll(delta: -20)
    #expect(state.hidden == false)
    #expect(state.accumulated == -20)
    state.scroll(delta: 20)
    #expect(state.accumulated == 20)
    #expect(state.hidden == false)
}

@Test func navBarIgnoresHorizontalMovement() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 100, vertical: false)
    #expect(state.hidden == false)
    #expect(state.accumulated == 0)
}

@Test func navBarShowsAtTheTopOfTheScroll() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 60)
    #expect(state.hidden == true)
    state.end(pixels: 0, minExtent: 0)
    #expect(state.hidden == false)
    // Flutter leaves `_travel` alone when the top shows the bar.
    #expect(state.accumulated == 60)
}

@Test func navBarShowsWhenTheTopIsReachedWithoutAScrollEnd() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 60)
    state.topReached()
    #expect(state.hidden == false)
    #expect(state.accumulated == 60)
}

@Test func navBarStaysHiddenWhenTheScrollEndsPartWayDown() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 60)
    state.end(pixels: 400, minExtent: 0)
    #expect(state.hidden == true)
}

@Test func navBarAlwaysShowsOnATabChange() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 60)
    state.tabChanged()
    #expect(state.hidden == false)
    #expect(state.accumulated == 60)
}

@Test func navBarKeepsTheCountSoOnePixelHidesItAgainAfterATabChange() {
    // Flutter does not reset `_travel` in `didUpdateWidget`: hidden at +60, a tab change shows the bar, and the next
    // single pixel downward is over 48 again, so the bar hides at once.
    var state = AzmnNavBarScroll()
    state.scroll(delta: 60)
    #expect(state.hidden == true)
    state.tabChanged()
    #expect(state.hidden == false)
    state.scroll(delta: 1)
    #expect(state.hidden == true)
}

@Test func navBarKeepsTheCountSoOnePixelHidesItAgainAfterTheTop() {
    var state = AzmnNavBarScroll()
    state.scroll(delta: 60)
    state.end(pixels: 0, minExtent: 0)
    #expect(state.hidden == false)
    state.scroll(delta: 1)
    #expect(state.hidden == true)
}
