package eg.edmn.azmn.feature.classifieds

import eg.edmn.azmn.core.network.ClassifiedQuery

/**
 * The two sections, as the server spells them. The label always comes from the server (the taxonomy carries it), so
 * there is no section name in this file: a slug is all the app is allowed to know.
 */
enum class ClassifiedSection(val slug: String) {
    Vehicles("vehicles"),
    RealEstate("real-estate"),
    ;

    val isVehicles: Boolean get() = this == Vehicles

    companion object {
        fun of(slug: String?): ClassifiedSection? = entries.firstOrNull { it.slug == slug }
    }
}

/**
 * The eight states a listing can be in. Kept as the wire strings, because the server owns the vocabulary and a status
 * the app does not know must still render as itself rather than as an empty chip.
 */
object ClassifiedStatus {
    const val DRAFT = "DRAFT"
    const val PENDING = "PENDING"
    const val ACTIVE = "ACTIVE"
    const val SOLD = "SOLD"
    const val RENTED = "RENTED"
    const val EXPIRED = "EXPIRED"
    const val REJECTED = "REJECTED"
    const val REMOVED = "REMOVED"
}

/** The phone-number request state on a listing, from the viewer's side. */
object PhoneRequest {
    const val NONE = "NONE"
    const val PENDING = "PENDING"
    const val APPROVED = "APPROVED"
    const val DECLINED = "DECLINED"
}

/**
 * EGP input to piastres, the same rule the Flutter app uses (`parseEgpToPiastres`): commas are grouping and are
 * stripped, at most nine whole digits, and at most two decimals. Anything else is not a number, and the screen says so
 * instead of sending a rounded guess.
 */
object ClassifiedMoney {
    private val pattern = Regex("^(\\d{1,9})(?:\\.(\\d{1,2}))?$")

    fun parseEgp(input: String): Int? {
        val text = input.trim().replace(",", "")
        val match = pattern.matchEntire(text) ?: return null
        val whole = match.groupValues[1].toIntOrNull() ?: return null
        val cents = match.groupValues[2].padEnd(2, '0')
        return whole * 100 + cents.toInt()
    }
}

/**
 * The browse filters. Every field is null when it is not applied, which is exactly what the query builder needs: an
 * empty string would be sent as a filter and match nothing.
 *
 * [activeCount] is what the filter button badges, and it counts the same fields the Flutter screen counts (the sort is
 * not a filter, and the category pill is).
 */
data class ClassifiedFilters(
    val category: String? = null,
    val area: String? = null,
    val governorateId: Int? = null,
    val priceMin: Int? = null,
    val priceMax: Int? = null,
    val brand: String? = null,
    val model: String? = null,
    val yearFrom: Int? = null,
    val yearTo: Int? = null,
    val mileageMax: Int? = null,
    val transmission: String? = null,
    val fuel: String? = null,
    val listingKind: String? = null,
    val propertyType: String? = null,
    val areaSqmMin: Int? = null,
    val areaSqmMax: Int? = null,
    val roomsMin: Int? = null,
    val finishing: String? = null,
    val sort: String = "newest",
) {
    val activeCount: Int
        get() = listOf(category, area, brand, model, transmission, fuel, listingKind, propertyType, finishing)
            .count { it != null } +
            listOf(governorateId, priceMin, priceMax, yearFrom, yearTo, mileageMax, areaSqmMin, areaSqmMax, roomsMin)
                .count { it != null }

    /** Clear everything the sheet owns. The sort survives: it is a pill on the screen, not a filter in the sheet. */
    fun cleared(): ClassifiedFilters = ClassifiedFilters(sort = sort)

    fun query(section: ClassifiedSection, page: Int): ClassifiedQuery = ClassifiedQuery(
        section = section.slug,
        category = category,
        governorateId = governorateId,
        area = area,
        priceMin = priceMin,
        priceMax = priceMax,
        brand = brand,
        model = model,
        yearFrom = yearFrom,
        yearTo = yearTo,
        mileageMax = mileageMax,
        transmission = transmission,
        fuel = fuel,
        listingKind = listingKind,
        propertyType = propertyType,
        areaSqmMin = areaSqmMin,
        areaSqmMax = areaSqmMax,
        roomsMin = roomsMin,
        finishing = finishing,
        sort = sort,
        page = page,
    )
}

/**
 * The fixed option lists of the vehicle and property forms. The values are the server's vocabulary; the labels are
 * string resources chosen by the screen, so this file stays free of copy.
 */
object ClassifiedOptions {
    val brands: List<String> = listOf(
        "toyota", "hyundai", "kia", "chevrolet", "nissan", "bmw", "mercedes",
        "fiat", "renault", "skoda", "mg", "chery", "other",
    )
    val transmissions: List<String> = listOf("AUTOMATIC", "MANUAL")
    val fuels: List<String> = listOf("PETROL", "DIESEL", "GAS", "ELECTRIC", "HYBRID")
    val conditions: List<String> = listOf("ZERO", "USED")
    val propertyTypes: List<String> = listOf(
        "APARTMENT", "VILLA", "TOWNHOUSE", "SHOP", "OFFICE", "CLINIC", "LAND", "CHALET", "OTHER",
    )
    val finishings: List<String> = listOf("BRICK", "SEMI_FINISHED", "FULLY_FINISHED", "SUPER_LUX")
    val listingKinds: List<String> = listOf("SALE", "RENT")
    val furnished: List<String> = listOf("YES", "NO")
    val paymentMethods: List<String> = listOf("CASH", "INSTALLMENT")

    /** The property types that must carry rooms and bathrooms, as the server validates them. */
    val residential: Set<String> = setOf("APARTMENT", "VILLA", "TOWNHOUSE", "CHALET")

    /** The three sorts the browse screen offers. */
    val sorts: List<String> = listOf("newest", "cheapest", "priciest")
}
