package eg.edmn.azmn.core.design

import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily

/**
 * The Material icon face Flutter draws with.
 *
 * Flutter renders `Icons.home_outlined` and its siblings from the MaterialIcons font, so a native tab bar drawn with
 * platform icons is a different picture, not a different style. The file under `res/font` is the one Flutter 3.47.8
 * ships (pinned by `bin/internal/material_fonts.version`): 1,645,184 bytes,
 * sha256 d9865b671a09d683d13a863089d8825e0f61a37696ce5d7d448bc8023aa62453. Its licence, CC BY 4.0, travels with it in
 * `res/raw/material_icons_license.txt`.
 *
 * The codepoints are read from the `codepoints` file in the same artifact (8,825 names), not from memory.
 */
object AzmnIcons {
    val fontFamily = FontFamily(Font(R.font.material_icons))

    // Outlined is the inactive state, rounded the active one, exactly as the Flutter router picks them.
    const val HomeOutlined = 0xF107
    const val HomeRounded = 0xF7F5
    const val GridViewOutlined = 0xF0D7
    const val GridViewRounded = 0xF7C4
    const val WalletOutlined = 0xEE33
    const val WalletRounded = 0xF520
    const val CartOutlined = 0xF37F
    const val CartRounded = 0xF0171
    const val BagOutlined = 0xF37D
    const val BagRounded = 0xF016F

    // The home header, the deal banner and the account rows. Same source as the five above.
    const val FavoriteRounded = 0xF738
    /** Flutter's `Icons.favorite_border_rounded`, the empty heart `EdmnSaveButton` draws when nothing is saved. */
    const val FavoriteBorderRounded = 0xF737
    /**
     * Flutter's `Icons.add_shopping_cart_rounded`: the add button on a product card, and the product page's bottom bar
     * (`browse_screens.dart:387-418`). Declared once - a second `const val` of the same name is a redeclaration error.
     */
    const val AddShoppingCartRounded = 0xF538
    const val KeyboardArrowDownRounded = 0xF82B
    const val PersonOutlineRounded = 0xF006C
    const val SearchRounded = 0xF013D
    /**
     * Flutter's clear button on the search pill (`controls.dart:264`), and one dot of the tracking timeline
     * (`status.dart:85-106`). Declared once - a second `const val` of the same name is a redeclaration error.
     */
    const val CloseRounded = 0xF647
    /** Flutter's cart stepper buttons (`motion_quantity_stepper.dart:60-70`). */
    const val AddRounded = 0xF537
    const val RemoveRounded = 0xF00F1
    /**
     * The services tab (`Icons.handyman_outlined` / `Icons.handyman_rounded`) and the «؟» that explains a screen
     * (`Icons.help_outline_rounded`), looked up by glyph name in the bundled MaterialIcons face.
     */
    const val HandymanOutlined = 0xF0DF
    const val HandymanRounded = 0xF7CC
    const val HelpOutlineRounded = 0xF7E4
    const val FlashOnRounded = 0xF76D
    /** Declares `matchTextDirection` in Flutter, so a right-to-left layout mirrors it. */
    const val ChevronRightRounded = 0xF63B
    /** Flutter's `Icons.chevron_left` (the baseline face), the row arrow on the classifieds strip. */
    const val ChevronLeft = 0xE15E

    // The password eye, read the same way from the same face: Flutter's `Icons.visibility_outlined` and
    // `Icons.visibility_off_outlined` (`controls.dart:200-211`).
    const val VisibilityOutlined = 0xF4A1
    const val VisibilityOffOutlined = 0xF4A0

    /** The section headers' leading icons (`layout.dart:352-355`), read from the same face. */
    const val DiamondOutlined = 0xF05E7
    const val NewReleasesOutlined = 0xF20E
    const val HistoryRounded = 0xF7EF
    const val LocalOfferOutlined = 0xF184
    const val BoltOutlined = 0xEEDD

    /** The product page's rating stars (`browse_screens.dart:449-452`): `Icons.star_rounded` and `star_border_rounded`. */
    const val StarRounded = 0xF01D4
    const val StarBorderRounded = 0xF01CF
    /** Flutter's `Icons.local_shipping_outlined`, the icon on the processing-days notice (`browse_screens.dart:512`). */
    const val LocalShippingOutlined = 0xF18E

    /** The four tones' own icons, the defaults `EdmnNotice` draws when a caller passes no icon. */
    const val CheckCircleOutlineRounded = 0xF634
    const val ErrorOutlineRounded = 0xF712
    const val HourglassTopRounded = 0xF800
    const val InfoOutlineRounded = 0xF815

    /** The price-alert chips' two states (`engage_widgets.dart:49`): `notifications_active_rounded` / `_none_rounded`. */
    const val NotificationsActiveRounded = 0xF0026
    const val NotificationsNoneRounded = 0xF0027
    const val ShareRounded = 0xF016A
    /** Flutter's `Icons.receipt_long_rounded`, the icon on the order's download-receipt button
     * (`orders_screens.dart:142-143`). */
    const val ReceiptLongRounded = 0xF00E1

    /** The tracking timeline's dots (`status.dart:85-106`). `Icons.circle` is drawn with the rounded face the font
     * carries, which is the same shape. */
    const val CheckRounded = 0xF636
    const val CircleRounded = 0xF640

    /** Flutter's `Icons.replay_rounded`, the icon on the "order again" entry and buttons (`orders_screens.dart:48`,
     * `:580`). */
    const val ReplayRounded = 0xF00FC

    /** The checkout's own icons (`checkout_screen.dart`), read from the same face: the location buttons, the payment
     * method marks, the notice icons and the recipient form's field icons. */
    const val LocationOnOutlined = 0xF193
    const val AddLocationAltOutlined = 0xEE44
    const val BoltRounded = 0xF5CA
    const val PhoneIphoneRounded = 0xF007F
    const val PaymentsOutlined = 0xF266
    const val AccountBalanceOutlined = 0xEE32
    const val ScheduleRounded = 0xF012B
    const val BadgeOutlined = 0xEEB8
    const val PhoneOutlined = 0xF290
    const val SignpostOutlined = 0xF0660
    const val LocationCityOutlined = 0xF190
    const val DomainOutlined = 0xEFE3
    const val StairsOutlined = 0xF3DB
    const val FlagOutlined = 0xF07B
    const val ExpandMoreRounded = 0xF720
    const val ExpandLessRounded = 0xF71F
    const val GavelRounded = 0xF7AD

    /** The character a codepoint names. A private-use glyph only draws in the icon face, so the family is set with it. */
    fun glyph(codepoint: Int): String = String(Character.toChars(codepoint))
}
