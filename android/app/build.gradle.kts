import java.io.FileInputStream
import java.security.KeyStore
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use(keystoreProperties::load)
}

val releaseStoreFilePath = keystoreProperties.getProperty("storeFile")?.trim()
val releaseStoreFile = releaseStoreFilePath
    ?.takeIf(String::isNotEmpty)
    ?.let(rootProject::file)
val releaseSigningProperties = listOf(
    "storeFile" to releaseStoreFilePath,
    "storePassword" to keystoreProperties.getProperty("storePassword")?.trim(),
    "keyAlias" to keystoreProperties.getProperty("keyAlias")?.trim(),
    "keyPassword" to keystoreProperties.getProperty("keyPassword")?.trim(),
)

val appProject = project
gradle.taskGraph.whenReady {
    val releaseTasks = allTasks.filter {
        it.project == appProject && it.name.endsWith("Release", ignoreCase = true)
    }
    if (releaseTasks.isNotEmpty()) {
        val missingProperties = releaseSigningProperties
            .filter { (_, value) -> value.isNullOrEmpty() }
            .map { (name, _) -> name }
        if (!keystorePropertiesFile.isFile || missingProperties.isNotEmpty()) {
            val missing = if (!keystorePropertiesFile.isFile) {
                "android/key.properties"
            } else {
                missingProperties.joinToString(", ")
            }
            throw GradleException(
                "Release signing is not configured. Create android/key.properties " +
                    "with non-empty storeFile, storePassword, keyAlias, and keyPassword values. " +
                    "Missing: $missing. Debug builds do not require release signing credentials."
            )
        }
        if (releaseStoreFile?.isFile != true) {
            throw GradleException(
                "Release signing keystore was not found at the path configured by " +
                    "storeFile in android/key.properties. Verify that the file exists and " +
                    "that the path is correct."
            )
        }

        try {
            val storePassword = keystoreProperties.getProperty("storePassword")
            val keyAlias = keystoreProperties.getProperty("keyAlias")
            val keyPassword = keystoreProperties.getProperty("keyPassword")
            val keyStore = KeyStore.getInstance(KeyStore.getDefaultType())
            FileInputStream(releaseStoreFile).use { input ->
                keyStore.load(input, storePassword.toCharArray())
            }
            if (!keyStore.isKeyEntry(keyAlias) ||
                keyStore.getKey(keyAlias, keyPassword.toCharArray()) == null
            ) {
                throw GradleException(
                    "Release signing credentials are invalid. Verify keyAlias and keyPassword " +
                        "in android/key.properties."
                )
            }
        } catch (error: GradleException) {
            throw error
        } catch (_: Exception) {
            throw GradleException(
                "Release signing credentials are invalid. Verify storePassword, keyAlias, " +
                    "keyPassword, and the keystore file configured in android/key.properties. " +
                    "Credential values are not displayed."
            )
        }
    }
}

android {
    namespace = "com.arnobrazz.thalcare_flutter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.arnobrazz.thalcare_flutter"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resourceConfigurations += listOf("en", "bn")
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = releaseStoreFile
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
