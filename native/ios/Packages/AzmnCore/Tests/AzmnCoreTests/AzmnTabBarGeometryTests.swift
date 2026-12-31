import Testing
@testable import AzmnCore

/// The floating bar's circle: five tabs, 72pt slots and the 1pt border inset the Flutter bar uses, so every number below is
/// `centerOf` from `motion_navigation.dart:107` written out. The bar is 362pt wide (360pt of slots plus the two 1pt borders).

@Test func ltrCircleSitsOnTheFirstSlotFromTheLeft() {
    #expect(AzmnTabBarGeometry.circleCentre(index: 0, count: 5, slot: 72, inset: 1, rtl: false) == 37)
}

@Test func rtlCircleSitsOnTheFirstSlotFromTheRight() {
    #expect(AzmnTabBarGeometry.circleCentre(index: 0, count: 5, slot: 72, inset: 1, rtl: true) == 325)
}

@Test func theTwoDirectionsAreMirrorImagesAroundTheMiddle() {
    let ltr = AzmnTabBarGeometry.circleOffsetFromCentre(index: 0, count: 5, width: 362, slot: 72, inset: 1, rtl: false)
    let rtl = AzmnTabBarGeometry.circleOffsetFromCentre(index: 0, count: 5, width: 362, slot: 72, inset: 1, rtl: true)
    #expect(ltr == -144)
    #expect(rtl == 144)
    #expect(ltr == -rtl)
}

@Test func everyTabHasItsOwnPlaceInBothDirections() {
    for rtl in [false, true] {
        let centres = (0 ..< 5).map {
            AzmnTabBarGeometry.circleCentre(index: Double($0), count: 5, slot: 72, inset: 1, rtl: rtl)
        }
        #expect(Set(centres).count == 5)
        #expect(centres.min()! == 37)
        #expect(centres.max()! == 325)
    }
}

@Test func anEmptyBarHasNoPlaceToPutTheCircle() {
    #expect(AzmnTabBarGeometry.circleCentre(index: 0, count: 0, slot: 72, inset: 1, rtl: false) == 0)
    #expect(AzmnTabBarGeometry.circleOffsetFromCentre(index: 0, count: 0, width: 362, slot: 0, inset: 1, rtl: true) == -181)
}
