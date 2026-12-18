package org.sammy.radiance

import java.net.URI
import java.net.URISyntaxException

/**
 * Pure URL validator for the configurable radiance URL (design decision 5).
 *
 * Returns the trimmed input when it is an `http`/`https` URL (scheme
 * case-insensitive) with a non-empty host; otherwise returns `null` — a
 * [URISyntaxException] (e.g. an internal space) also yields `null`. Pure like
 * [RetryBackoff], so it is unit-tested directly (T-RADIANCE-DISPLAY-015).
 */
object UrlValidation {

    fun validateRadianceUrl(raw: String): String? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        val uri = try {
            URI(trimmed)
        } catch (e: URISyntaxException) {
            return null
        }
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "http" && scheme != "https") return null
        val host = uri.host ?: return null
        if (host.isEmpty()) return null
        return trimmed
    }
}