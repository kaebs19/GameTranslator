plugins { id("com.android.application") }

android {
    namespace = "com.gametranslator.tv"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.gametranslator.tv"
        minSdk = 26
        targetSdk = 35
        versionCode = 3
        versionName = "2.0"
    }
}

dependencies {
    // QR code drawing only; pure Java, no Android dependencies.
    implementation("com.google.zxing:core:3.5.3")
    testImplementation("junit:junit:4.13.2")
    // The real org.json for unit tests (android.jar only has stubs there).
    testImplementation("org.json:json:20240303")
}
