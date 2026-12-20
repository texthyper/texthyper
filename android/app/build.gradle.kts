plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
}

android {
    namespace = "com.texthyper.app"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.texthyper.app"
        minSdk = 29
        targetSdk = 36
        versionCode = 4
        versionName = "0.3.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    signingConfigs {
        // The Play upload key; bin/bundle-release fills these in from 1Password.
        val keystore = System.getenv("TEXTHYPER_UPLOAD_KEYSTORE")
        if (keystore != null) {
            create("upload") {
                storeFile = file(keystore)
                storePassword = System.getenv("TEXTHYPER_UPLOAD_PASSWORD")
                keyAlias = "upload"
                keyPassword = System.getenv("TEXTHYPER_UPLOAD_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            // The Mac's Rails app, through `adb reverse tcp:3000 tcp:3000`.
            buildConfigField("String", "DEFAULT_SERVER_URL", "\"http://app.localhost:3000\"")        }
        release {
            buildConfigField("String", "DEFAULT_SERVER_URL", "\"https://app.texthyper.com\"")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // Without the upload key, release builds are debug-signed so they
            // still install for testing; Play rejects those.
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
        unitTests.all {
            // Robolectric reaches into FileDescriptor internals on SDK 36.
            it.jvmArgs("--add-opens=java.base/jdk.internal.access=ALL-UNNAMED", "--add-opens=java.base/java.io=ALL-UNNAMED")
        }
    }
}

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}

// The reader runs the repository's shared reader/ module unchanged, as the
// web app and the iOS app do, with the web app's fonts; both are copied in at
// build time, never forked.
abstract class CopyReaderAssets : DefaultTask() {
    @get:InputFiles
    abstract val reader: ConfigurableFileCollection

    @get:InputFiles
    abstract val fonts: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun copy() {
        val root = outputDir.get().asFile
        root.deleteRecursively()
        mapOf("reader" to reader, "fonts" to fonts).forEach { (dir, files) ->
            val target = root.resolve(dir).apply { mkdirs() }
            files.files.forEach { it.copyTo(target.resolve(it.name)) }
        }
    }
}

val copyReaderAssets = tasks.register<CopyReaderAssets>("copyReaderAssets") {
    reader.from(rootProject.file("../reader/reader.js"), rootProject.file("../reader/reader.css"))
    fonts.from(
        rootProject.file("../vendor/fonts/Literata.ttf"),
        rootProject.file("../vendor/fonts/Literata-Italic.ttf"),
        rootProject.file("../vendor/fonts/Geist.ttf"),
        rootProject.file("../vendor/fonts/InstrumentSerif-Regular.ttf"),
    )
}

androidComponents {
    onVariants { variant ->
        variant.sources.assets?.addGeneratedSourceDirectory(copyReaderAssets, CopyReaderAssets::outputDir)
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.androidx.navigation.compose)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons.extended)
    implementation(libs.compose.adaptive)
    implementation(libs.compose.adaptive.layout)
    implementation(libs.compose.adaptive.navigation)
    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    ksp(libs.androidx.room.compiler)
    implementation(libs.androidx.work.runtime)
    implementation(libs.androidx.datastore.preferences)
    implementation(libs.androidx.webkit)
    implementation(libs.okhttp)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.coil.compose)
    implementation(libs.coil.network.okhttp)
    implementation(libs.play.review)
    debugImplementation(libs.compose.ui.tooling)
    debugImplementation(libs.compose.ui.test.manifest)

    testImplementation(libs.junit)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.ui.test.junit4)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.uiautomator)
}
