import java.util.Properties

plugins { id("com.android.application") }

// Release signing for Google Play. keystore.properties and the .jks file stay on the developer's
// machine (git-ignored); see Docs/GOOGLE_PLAY_TV.md. Without them only debug builds can be made.
val keystoreFile = rootProject.file("keystore.properties")
val keystore = Properties().apply { if (keystoreFile.exists()) keystoreFile.inputStream().use(::load) }

android {
    namespace = "com.gametranslator.tv"
    compileSdk = 36

    defaultConfig {
        // Not com.gametranslator.tv: that name is already used on Android with someone else's key.
        applicationId = "app.subgg.tv"
        minSdk = 26
        targetSdk = 35
        versionCode = 4
        versionName = "2.1"
    }

    signingConfigs {
        if (keystoreFile.exists()) {
            create("release") {
                storeFile = rootProject.file(keystore.getProperty("storeFile"))
                storePassword = keystore.getProperty("storePassword")
                keyAlias = keystore.getProperty("keyAlias")
                keyPassword = keystore.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (keystoreFile.exists()) signingConfig = signingConfigs.getByName("release")
        }
    }
}

dependencies {
    // QR code drawing only; pure Java, no Android dependencies.
    implementation("com.google.zxing:core:3.5.3")
    testImplementation("junit:junit:4.13.2")
    // The real org.json for unit tests (android.jar only has stubs there).
    testImplementation("org.json:json:20240303")
}
