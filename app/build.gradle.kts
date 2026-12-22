plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "org.sammy.radiance"
    compileSdk = 34

    defaultConfig {
        applicationId = "org.sammy.radiance"
        minSdk = 32
        targetSdk = 32
        versionCode = 3
        versionName = "0.3.0"
    }

    buildTypes {
        // Default debug signing (host debug keystore) — sufficient for sideloading
        // (design decision 9); no custom signing config needed.
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    // Test-only; the app itself has zero dependencies (design decision 2).
    testImplementation("junit:junit:4.13.2")
}