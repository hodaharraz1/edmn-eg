package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Test

/** Number fields turn what an Arabic keyboard types into the digits the app and the server read. */
class LatinDigitsTest {
    @Test
    fun `arabic indic digits become western`() {
        assertEquals("500", azmnLatinDigits("\u0665\u0660\u0660"))
    }

    @Test
    fun `persian digits become western`() {
        assertEquals("1234567890", azmnLatinDigits("\u06f1\u06f2\u06f3\u06f4\u06f5\u06f6\u06f7\u06f8\u06f9\u06f0"))
    }

    @Test
    fun `arabic decimal and thousands marks`() {
        assertEquals("1250.5", azmnLatinDigits("\u0661\u066c\u0662\u0665\u0660\u066b\u0665"))
    }

    @Test
    fun `empty stays empty`() {
        assertEquals("", azmnLatinDigits(""))
    }

    @Test
    fun `a mixed value converts only the digits`() {
        assertEquals("500 12", azmnLatinDigits("\u0665\u0660\u0660 \u06f1\u06f2"))
        assertEquals("1,250.50 EGP", azmnLatinDigits("1,250.50 EGP"))
    }

    @Test
    fun `western digits and other text are left as typed`() {
        assertEquals("01012345678", azmnLatinDigits("01012345678"))
        assertEquals("abc \u062c.\u0645", azmnLatinDigits("abc \u062c.\u0645"))
    }
}
