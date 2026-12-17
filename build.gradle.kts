// Toolchain pins (design decision 3): JDK-17-compatible pair, pinned at implementation.
// AGP 8.7.3 requires Gradle 8.9+; the wrapper pins Gradle 8.11.1.
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "2.0.21" apply false
}