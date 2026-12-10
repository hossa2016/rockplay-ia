plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.rockplayia.rockplay"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.rockplayia.rockplay"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Solo 64 bits (como libflutter.so en la compilación): los plugins (el
    // lector de texto de ML Kit) metían ~18,7 MB de librerías x86_64 y
    // armeabi-v7a que ningún teléfono usaba. (ndk.abiFilters no sirvió:
    // el plugin de Flutter lo ignora.)
    packaging {
        jniLibs {
            excludes += listOf("lib/x86_64/**", "lib/armeabi-v7a/**", "lib/x86/**")
        }
    }

    // Firma de release: la clave NO está en el repo. En GitHub Actions el
    // workflow escribe app/release.keystore desde el secret
    // RELEASE_KEYSTORE_B64 y pasa la contraseña en RELEASE_KEYSTORE_PASSWORD.
    // En tu computador, sin esas dos cosas, se firma con la clave de debug
    // (sirve para probar, pero esa APK no actualiza la que ya está instalada).
    val releaseKeystore = file("release.keystore")
    val releasePassword = System.getenv("RELEASE_KEYSTORE_PASSWORD") ?: ""
    val hasReleaseKey = releaseKeystore.exists() && releasePassword.isNotEmpty()
    // Una APK de release firmada con la clave de debug no actualiza la
    // instalada y es fácil repartirla por error: sin la clave real el
    // release falla, salvo que se pida a propósito con ALLOW_DEBUG_SIGNING=1
    // (lo usa la comprobación de compilación de los PR).
    val allowDebugSigning = System.getenv("ALLOW_DEBUG_SIGNING") == "1"
    val wantsRelease = gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }
    if (wantsRelease && !hasReleaseKey && !allowDebugSigning) {
        throw GradleException(
            "Falta la clave de firma (android/app/release.keystore y RELEASE_KEYSTORE_PASSWORD). " +
                "Para una prueba local firmada con debug: ALLOW_DEBUG_SIGNING=1."
        )
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("rp") {
                storeFile = releaseKeystore
                storePassword = releasePassword
                keyAlias = System.getenv("RELEASE_KEY_ALIAS") ?: "rockplay"
                keyPassword = releasePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "rp" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Lector de texto de flyers: la versión de los servicios de Google (el
// modelo lo baja el teléfono) en vez de la que venía dentro de la APK
// (~4 MB menos). Misma API: el plugin no cambia.
configurations.all {
    exclude(group = "com.google.mlkit", module = "text-recognition")
}

dependencies {
    implementation("com.google.android.gms:play-services-mlkit-text-recognition:19.0.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Script de inicio en el WebView del video (MainActivity: keepVisible).
    implementation("androidx.webkit:webkit:1.15.0")
}
