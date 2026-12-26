import Testing
@testable import AzmnCore

/// The arc Flutter draws, checked against numbers computed from its own formula: the path advances once per 1333 ms, the
/// ring turns once per 2222 ms, and the head and the tail each sweep half a cycle on `Curves.fastOutSlowIn`.

@Test func spinnerArcAtTheStartOfAPathCycleIsTheMinimumSliver() {
    let arc = AzmnSpinnerGeometry.arc(elapsed: 0)
    #expect(abs(arc.start - -1.5707963267948966) < 1e-9)
    #expect(abs(arc.sweep - 0.001) < 1e-9)
}

@Test func spinnerArcMidwayThroughTheHeadSweep() {
    let arc = AzmnSpinnerGeometry.arc(elapsed: 0.33325)
    #expect(abs(arc.start - -0.23576083482722676) < 1e-9)
    #expect(abs(arc.sweep - 3.6547465761166724) < 1e-9)
}

@Test func spinnerArcIsLongestWhenTheHeadMeetsTheEndOfItsSweep() {
    let arc = AzmnSpinnerGeometry.arc(elapsed: 0.6665)
    #expect(abs(arc.start - 1.099274657140443) < 1e-9)
    #expect(abs(arc.sweep - 4.71238898038469) < 1e-9)
    #expect(abs(arc.sweep - AzmnSpinnerGeometry.maxSweep) < 1e-9)
}

@Test func spinnerArcShrinksBackToOnePathLater() {
    let arc = AzmnSpinnerGeometry.arc(elapsed: 1.333)
    #expect(abs(arc.sweep - 0.001) < 1e-9)
}

@Test func spinnerArcAfterOneFullTurnOfTheRing() {
    let arc = AzmnSpinnerGeometry.arc(elapsed: 2.222)
    #expect(abs(arc.start - 1.6377237127924413) < 1e-9)
    #expect(abs(arc.sweep - 2.5514592892749683) < 1e-9)
}

@Test func spinnerArcFiveSecondsIn() {
    let arc = AzmnSpinnerGeometry.arc(elapsed: 5.0)
    #expect(abs(arc.start - 4.84682783357767) < 1e-9)
    #expect(abs(arc.sweep - 1.0465452397869361) < 1e-9)
}

@Test func spinnerSweepStaysInsideFluttersBounds() {
    for step in 0 ... 400 {
        let sweep = AzmnSpinnerGeometry.arc(elapsed: Double(step) * 0.013).sweep
        #expect(sweep >= AzmnSpinnerGeometry.minSweep)
        #expect(sweep <= AzmnSpinnerGeometry.maxSweep + 1e-12)
    }
}
