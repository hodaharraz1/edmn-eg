import Foundation

/// Piastres to the pounds a buyer reads. The app has its own money formatter for its screens, but its design components are
/// internal to the app and the kit cannot reach them, so the one conversion this package needs lives here. It follows the
/// same rule: the server stores piastres, the user reads pounds with up to two decimals in the device's locale.
public enum ClassifiedsMoney {
    public static func egp(_ piastres: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        let pounds = Decimal(piastres) / 100
        let number = formatter.string(from: pounds as NSDecimalNumber) ?? "\(piastres / 100)"
        return "\(number) \(String(localized: "priceEgp"))"
    }
}
