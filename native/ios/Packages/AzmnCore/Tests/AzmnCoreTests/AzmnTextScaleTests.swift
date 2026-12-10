import SwiftUI
import Testing
@testable import AzmnCore

/// The reader's text size must stay inside the range the Flutter app clamps to: `apps/customer_mobile/lib/src/app.dart:28`
/// wraps the whole app in `clamp(minScaleFactor: 0.85, maxScaleFactor: 1.35)`.

@Test func textScaleRangeIsFluttersRange() {
    #expect(AzmnTextScale.min == 0.85)
    #expect(AzmnTextScale.max == 1.35)
}

@Test func textScaleRootAppliesTheBracket() {
    #expect(AzmnTextScale.dynamicTypeRange.lowerBound == DynamicTypeSize.xSmall)
    #expect(AzmnTextScale.dynamicTypeRange.upperBound == DynamicTypeSize.xxxLarge)
}

/// iOS cannot land on 0.85: the HIG body sizes are 14/15/16/17/19/21/23 over a 17pt default, so the category steps are
/// 0.8235, 0.8824, 0.9412, 1.0, 1.1176, 1.2353 and 1.3529. The ceiling matches Flutter's 1.35 to within 0.003; the floor
/// is 0.8235, three points under it, and that gap is the accepted difference recorded on the parity issue.
@Test func textScaleCategoryStepsBracketFluttersRange() {
    #expect(abs(AzmnTextScale.dynamicTypeFloor - 14.0 / 17.0) < 0.0001)
    #expect(abs(AzmnTextScale.dynamicTypeCeiling - 23.0 / 17.0) < 0.0001)
    #expect(abs(AzmnTextScale.dynamicTypeCeiling - AzmnTextScale.max) < 0.003)
    #expect(AzmnTextScale.dynamicTypeFloor < AzmnTextScale.min)
    // No category sits on 0.85: the nearest above it is `.small` at 15/17 = 0.8824.
    #expect(abs(15.0 / 17.0 - AzmnTextScale.min) > 0.03)
}
