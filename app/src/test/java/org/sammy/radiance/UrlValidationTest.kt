package org.sammy.radiance

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** T-RADIANCE-DISPLAY-015: the validator accepts http/https and rejects invalid input. */
class UrlValidationTest {

    @Test
    fun urlValidationAcceptsHttpAndHttpsAndRejectsInvalid() {
        // Accepted: http/https with a non-empty host, returned as entered...
        assertEquals(
            "http://192.168.1.79:8000/",
            UrlValidation.validateRadianceUrl("http://192.168.1.79:8000/")
        )
        assertEquals(
            "https://example.org/app",
            UrlValidation.validateRadianceUrl("https://example.org/app")
        )
        // ...the scheme is case-insensitive...
        assertEquals(
            "HTTP://192.168.1.79:8000/",
            UrlValidation.validateRadianceUrl("HTTP://192.168.1.79:8000/")
        )
        assertEquals(
            "HtTpS://example.org/app",
            UrlValidation.validateRadianceUrl("HtTpS://example.org/app")
        )
        // ...and surrounding whitespace is trimmed before accepting.
        assertEquals(
            "http://192.168.1.79:8000/",
            UrlValidation.validateRadianceUrl("  http://192.168.1.79:8000/  ")
        )

        // Rejected: empty/whitespace-only...
        assertNull(UrlValidation.validateRadianceUrl(""))
        assertNull(UrlValidation.validateRadianceUrl("   "))
        // ...no scheme...
        assertNull(UrlValidation.validateRadianceUrl("192.168.1.79:8000"))
        // ...other schemes...
        assertNull(UrlValidation.validateRadianceUrl("ftp://192.168.1.79/"))
        // ...missing host...
        assertNull(UrlValidation.validateRadianceUrl("http:///"))
        // ...and malformed URIs (an internal space is illegal).
        assertNull(UrlValidation.validateRadianceUrl("http://192.168.1.79:8000/ /"))
    }
}