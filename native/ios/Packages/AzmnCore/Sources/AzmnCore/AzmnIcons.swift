import CoreText
import SwiftUI

/// The Material icon face Flutter draws with.
///
/// Flutter renders `Icons.home_outlined` and its siblings from the MaterialIcons font, so a native tab bar drawn with
/// SF Symbols is a different picture, not a different style. The file here is the one Flutter 3.47.8 ships
/// (`bin/internal/material_fonts.version` pins the artifact; the bytes are the SDK's
/// `bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf`, 1,645,184 bytes,
/// sha256 d9865b671a09d683d13a863089d8825e0f61a37696ce5d7d448bc8023aa62453). Its licence, CC BY 4.0, travels with it.
///
/// The codepoints below are read from the `codepoints` file in the same artifact (8,825 names), not from memory.
public enum AzmnIcons {
    public static let fontName = "MaterialIcons-Regular"

    // Outlined is the inactive state, rounded the active one, exactly as the Flutter router picks them.
    public static let homeOutlined: UInt32 = 0xF107
    public static let homeRounded: UInt32 = 0xF7F5
    public static let gridViewOutlined: UInt32 = 0xF0D7
    public static let gridViewRounded: UInt32 = 0xF7C4
    public static let walletOutlined: UInt32 = 0xEE33
    public static let walletRounded: UInt32 = 0xF520
    public static let cartOutlined: UInt32 = 0xF37F
    public static let cartRounded: UInt32 = 0xF0171
    public static let bagOutlined: UInt32 = 0xF37D
    public static let bagRounded: UInt32 = 0xF016F

    // The home header, the deal banner and the account rows. Same source as the five above.
    public static let favoriteRounded: UInt32 = 0xF738
    /// Flutter's `Icons.favorite_border_rounded`, the empty heart `EdmnSaveButton` draws when nothing is saved.
    public static let favoriteBorderRounded: UInt32 = 0xF737
    /// Flutter's `Icons.add_shopping_cart_rounded`: the add button on a product card, and the product page's
    /// bottom bar (`browse_screens.dart:387-418`). Declared once - a second `static let` of the same name in one enum
    /// is an `invalid redeclaration` error.
    public static let addShoppingCartRounded: UInt32 = 0xF538
    public static let keyboardArrowDownRounded: UInt32 = 0xF82B
    public static let personOutlineRounded: UInt32 = 0xF006C
    public static let searchRounded: UInt32 = 0xF013D
    /// Flutter's clear button on the search pill (`controls.dart:264`), and one dot of the tracking timeline
    /// (`status.dart:85-106`). Declared once - a second `static let` of the same name in one enum is an
    /// `invalid redeclaration` error.
    public static let closeRounded: UInt32 = 0xF647
    /// Flutter's cart stepper buttons (`motion_quantity_stepper.dart:60-70`).
    public static let addRounded: UInt32 = 0xF537
    public static let removeRounded: UInt32 = 0xF00F1
    /// The services tab (`Icons.handyman_outlined` / `Icons.handyman_rounded`) and the «؟» that explains a screen
    /// (`Icons.help_outline_rounded`), looked up by glyph name in the bundled MaterialIcons face.
    public static let handymanOutlined: UInt32 = 0xF0DF
    public static let handymanRounded: UInt32 = 0xF7CC
    public static let helpOutlineRounded: UInt32 = 0xF7E4
    public static let flashOnRounded: UInt32 = 0xF76D
    /// Declares `matchTextDirection` in Flutter, so a right-to-left layout mirrors it.
    public static let chevronRightRounded: UInt32 = 0xF63B
    /// Flutter's `Icons.chevron_left` (the baseline face), the row arrow on the classifieds strip.
    public static let chevronLeft: UInt32 = 0xE15E

    // The password eye, read the same way from the same face: Flutter's `Icons.visibility_outlined` and
    // `Icons.visibility_off_outlined` (`controls.dart:200-211`).
    public static let visibilityOutlined: UInt32 = 0xF4A1
    public static let visibilityOffOutlined: UInt32 = 0xF4A0

    // The section headers' leading icons (`layout.dart:352-355`), read from the same face.
    public static let diamondOutlined: UInt32 = 0xF05E7
    public static let newReleasesOutlined: UInt32 = 0xF20E
    public static let historyRounded: UInt32 = 0xF7EF
    public static let localOfferOutlined: UInt32 = 0xF184
    public static let boltOutlined: UInt32 = 0xEEDD

    // The product page's rating stars (`browse_screens.dart:449-452`), read from the same face: Flutter's
    // `Icons.star_rounded` and `Icons.star_border_rounded`.
    public static let starRounded: UInt32 = 0xF01D4
    public static let starBorderRounded: UInt32 = 0xF01CF
    /// Flutter's `Icons.local_shipping_outlined`, the icon on the processing-days notice (`browse_screens.dart:512`).
    public static let localShippingOutlined: UInt32 = 0xF18E

    // The four tones' own icons, the defaults `EdmnNotice` draws when a caller passes no icon (`layout.dart`).
    public static let checkCircleOutlineRounded: UInt32 = 0xF634
    public static let errorOutlineRounded: UInt32 = 0xF712
    public static let hourglassTopRounded: UInt32 = 0xF800
    public static let infoOutlineRounded: UInt32 = 0xF815

    /// The price-alert chips' two states (`engage_widgets.dart:49`), `Icons.notifications_active_rounded` and
    /// `Icons.notifications_none_rounded`, read from the same face.
    public static let notificationsActiveRounded: UInt32 = 0xF0026
    public static let notificationsNoneRounded: UInt32 = 0xF0027
    /// `Icons.share_rounded`, read from the same face.
    public static let shareRounded: UInt32 = 0xF016A
    /// Flutter's `Icons.receipt_long_rounded`, the icon on the order's download-receipt button
    /// (`orders_screens.dart:142-143`), read from the same face.
    public static let receiptLongRounded: UInt32 = 0xF00E1
    /// The tracking timeline's dots (`status.dart:85-106`). `Icons.circle` is drawn with the rounded face the font
    /// carries, which is the same shape.
    public static let checkRounded: UInt32 = 0xF636
    public static let circleRounded: UInt32 = 0xF640
    /// Flutter's `Icons.replay_rounded`, the icon on the "order again" entry and buttons (`orders_screens.dart:48`,
    /// `:580`).
    public static let replayRounded: UInt32 = 0xF00FC

    // The checkout: Flutter's marks for the location card, the payment methods, the recipient fields and the
    // mandatory-rights notice (`checkout_screen.dart:155-393`). Same source as the constants above: the `codepoints`
    // file in the MaterialIcons artifact Flutter ships, never memory.
    public static let locationOnOutlined: UInt32 = 0xF193
    public static let addLocationAltOutlined: UInt32 = 0xEE44
    public static let boltRounded: UInt32 = 0xF5CA
    public static let phoneIphoneRounded: UInt32 = 0xF007F
    public static let paymentsOutlined: UInt32 = 0xF266
    public static let accountBalanceOutlined: UInt32 = 0xEE32
    public static let scheduleRounded: UInt32 = 0xF012B
    public static let badgeOutlined: UInt32 = 0xEEB8
    public static let phoneOutlined: UInt32 = 0xF290
    public static let signpostOutlined: UInt32 = 0xF0660
    public static let locationCityOutlined: UInt32 = 0xF190
    public static let domainOutlined: UInt32 = 0xEFE3
    public static let stairsOutlined: UInt32 = 0xF3DB
    public static let flagOutlined: UInt32 = 0xF07B
    public static let expandMoreRounded: UInt32 = 0xF720
    public static let expandLessRounded: UInt32 = 0xF71F
    public static let gavelRounded: UInt32 = 0xF7AD

    /// Registers the bundled face once per process, the same way `AzmnCairo` registers the text face.
    public static func register() {
        _ = registered
    }

    private static let registered: Void = {
        guard let url = resourceURL() else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    /// Where the face sits in this package's resource bundle. Internal so the tests can assert it ships.
    static func resourceURL() -> URL? {
        Bundle.module.url(forResource: fontName, withExtension: "otf")
    }

    /// One glyph at one size. A private-use codepoint only draws in the icon face, so the family is always named here.
    public static func glyph(_ codepoint: UInt32, size: CGFloat) -> Text {
        register()
        let scalar = UnicodeScalar(codepoint) ?? UnicodeScalar(0x3F)!
        return Text(String(Character(scalar))).font(.custom(fontName, size: size))
    }
}
