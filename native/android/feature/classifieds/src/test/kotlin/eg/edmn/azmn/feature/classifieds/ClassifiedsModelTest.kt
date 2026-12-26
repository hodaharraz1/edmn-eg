package eg.edmn.azmn.feature.classifieds

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The rules the Flutter wizard and filter sheet enforce, asserted here so a native regression fails a test instead of
 * reaching the server as a rejected ad.
 */
class ClassifiedsModelTest {

    @Test
    fun egpParsesWholePoundsAndCents() {
        assertEquals(125_000, ClassifiedMoney.parseEgp("1250"))
        assertEquals(125_050, ClassifiedMoney.parseEgp("1,250.5"))
        assertEquals(125_099, ClassifiedMoney.parseEgp("1,250.99"))
        assertEquals(0, ClassifiedMoney.parseEgp("0"))
    }

    @Test
    fun egpRejectsJunkAndMoreThanTwoDecimals() {
        assertNull(ClassifiedMoney.parseEgp(""))
        assertNull(ClassifiedMoney.parseEgp("abc"))
        assertNull(ClassifiedMoney.parseEgp("12.345"))
        assertNull(ClassifiedMoney.parseEgp("-5"))
        assertNull(ClassifiedMoney.parseEgp("1 250"))
    }

    @Test
    fun filtersCountOnlyWhatIsSet() {
        assertEquals(0, ClassifiedFilters().activeCount)
        val filters = ClassifiedFilters(category = "sedans", priceMin = 100, brand = "toyota")
        assertEquals(3, filters.activeCount)
        assertEquals(0, filters.cleared().activeCount)
        assertEquals("newest", filters.cleared().sort)
    }

    @Test
    fun browseQueryOmitsNullFilters() {
        val query = ClassifiedFilters(category = "sedans").query(ClassifiedSection.Vehicles, page = 2)
        assertEquals("vehicles", query.section)
        assertEquals("sedans", query.category)
        assertEquals(2, query.page)
        assertNull(query.governorateId)
        assertNull(query.priceMin)
    }

    @Test
    fun sectionStepNeedsASectionThenACategory() {
        assertEquals(WizardProblem.PickSection, ClassifiedDraft().validate(WizardStep.Section, 0))
        assertEquals(WizardProblem.PickCategory, ClassifiedDraft(section = ClassifiedSection.Vehicles).validate(WizardStep.Section, 0))
        assertNull(ClassifiedDraft(section = ClassifiedSection.Vehicles, category = "sedans").validate(WizardStep.Section, 0))
    }

    @Test
    fun vehicleSpecsGateTheStep() {
        val draft = ClassifiedDraft(
            section = ClassifiedSection.Vehicles,
            category = "sedans",
            title = "Toyota Corolla 2019",
            description = "a".repeat(30),
            brand = "toyota",
            model = "Corolla",
            year = "2019",
            mileage = "120000",
            transmission = "AUTOMATIC",
            fuel = "PETROL",
            condition = "USED",
        )
        assertNull(draft.validate(WizardStep.Specs, 0))
        assertEquals(WizardProblem.Required, draft.copy(title = "ab").validate(WizardStep.Specs, 0))
        assertEquals(WizardProblem.DescriptionTooShort, draft.copy(description = "too short").validate(WizardStep.Specs, 0))
        assertEquals(WizardProblem.SpecsInvalid, draft.copy(brand = null).validate(WizardStep.Specs, 0))
        assertEquals(WizardProblem.InvalidNumber, draft.copy(year = "abcd").validate(WizardStep.Specs, 0))
        assertEquals(WizardProblem.InvalidNumber, draft.copy(license = "123-2019").validate(WizardStep.Specs, 0))
        assertNull(draft.copy(license = "1234-05").validate(WizardStep.Specs, 0))
    }

    @Test
    fun propertySpecsNeedRoomsAndBathroomsWhenResidential() {
        val draft = ClassifiedDraft(
            section = ClassifiedSection.RealEstate,
            category = "apartments",
            title = "Apartment in Damietta",
            description = "b".repeat(30),
            listingKind = "SALE",
            propertyType = "APARTMENT",
            finishing = "FULLY_FINISHED",
            furnished = "NO",
            paymentMethod = "CASH",
            areaSqm = "120",
        )
        assertEquals(WizardProblem.SpecsInvalid, draft.validate(WizardStep.Specs, 0))
        assertNull(draft.copy(rooms = "3", bathrooms = "2").validate(WizardStep.Specs, 0))
        assertEquals(
            WizardProblem.SpecsInvalid,
            draft.copy(rooms = "3", bathrooms = "2", paymentMethod = "INSTALLMENT").validate(WizardStep.Specs, 0),
        )
        assertNull(
            draft.copy(rooms = "3", bathrooms = "2", paymentMethod = "INSTALLMENT", downPayment = "50000")
                .validate(WizardStep.Specs, 0),
        )
    }

    @Test
    fun propertyFloorThatIsNotANumberIsRefusedOnTheSpecsStep() {
        val draft = ClassifiedDraft(
            section = ClassifiedSection.RealEstate,
            category = "apartments",
            title = "Apartment in Damietta",
            description = "b".repeat(30),
            listingKind = "SALE",
            propertyType = "APARTMENT",
            finishing = "FULLY_FINISHED",
            furnished = "NO",
            paymentMethod = "CASH",
            areaSqm = "120",
            rooms = "3",
            bathrooms = "2",
        )
        // The floor field takes free text: a word is refused here instead of crashing the payload later.
        assertEquals(WizardProblem.InvalidNumber, draft.copy(floor = "أرضي").validate(WizardStep.Specs, 0))
        assertNull(draft.copy(floor = "-1").validate(WizardStep.Specs, 0))
        val accepted = draft.copy(floor = "٣")
        assertNull(accepted.validate(WizardStep.Specs, 0))
        assertTrue(accepted.specsJson().contains("\"floor\":3"))
    }

    @Test
    fun photosStepNeedsThreeAndAcceptsTwenty() {
        val draft = ClassifiedDraft(section = ClassifiedSection.Vehicles, category = "sedans")
        assertEquals(WizardProblem.PhotosCount, draft.validate(WizardStep.Photos, 2))
        assertNull(draft.validate(WizardStep.Photos, 3))
        assertNull(draft.validate(WizardStep.Photos, ClassifiedDraft.MAX_PHOTOS))
    }

    @Test
    fun priceStepNeedsPriceGovernorateAndArea() {
        val draft = ClassifiedDraft(section = ClassifiedSection.Vehicles, category = "sedans")
        assertEquals(WizardProblem.InvalidNumber, draft.validate(WizardStep.Price, 3))
        assertEquals(WizardProblem.GovernoratePick, draft.copy(price = "100").validate(WizardStep.Price, 3))
        assertEquals(WizardProblem.Required, draft.copy(price = "100", governorateId = 1, area = "d").validate(WizardStep.Price, 3))
        assertNull(draft.copy(price = "100", governorateId = 1, area = "Damietta").validate(WizardStep.Price, 3))
    }

    @Test
    fun specsJsonCarriesOnlyTheKeysWithValues() {
        val vehicle = ClassifiedDraft(
            section = ClassifiedSection.Vehicles,
            brand = "toyota",
            model = "Corolla",
            year = "2019",
            mileage = "120000",
            transmission = "AUTOMATIC",
            fuel = "PETROL",
            condition = "USED",
            color = "White",
        )
        val json = vehicle.specsJson()
        assertTrue(json.contains("\"brand\":\"toyota\""))
        assertTrue(json.contains("\"color\":\"White\""))
        assertFalse(json.contains("license"))
        assertTrue(json.startsWith("{"))
        assertTrue(json.endsWith("}"))
    }
}
