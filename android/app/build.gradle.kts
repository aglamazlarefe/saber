import com.android.build.gradle.internal.api.ApkVariantOutputImpl
import java.io.FileInputStream
import java.net.URI
import java.nio.file.Files
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.security.MessageDigest
import java.util.Properties
import java.util.zip.ZipFile

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val fallbackKeystorePropertiesFile = rootProject.file("fallback-key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
} else if (fallbackKeystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(fallbackKeystorePropertiesFile))
}

android {
    namespace = "com.adilhanney.saber"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // https://flutter.dev/to/review-gradle-config
        applicationId = "com.adilhanney.saber"
        // If you change this minSdk, also update patches/pre/remove_proprietary_dependencies.sh.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            // The Word engine is only added for arm64.
            // The Flutter Gradle Plugin adds more ABIs by default, so clear them.
            abiFilters.clear()
            abiFilters += "arm64-v8a"
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
        debug {
            signingConfig = signingConfigs.getByName("release")
        }
    }

    packaging {
        jniLibs.pickFirsts.add("lib/*/libc++_shared.so")
        // LibreOffice needs its libraries to be extracted at install time
        jniLibs.useLegacyPackaging = true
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

dependencies {
    implementation("org.jetbrains.kotlin:kotlin-stdlib-jdk7:2.2.10")
    implementation("com.google.android.material:material:1.14.0")
}

/**
 * Adds the LibreOffice engine (used to import Word files) to the app.
 *
 * Its libraries and assets are taken from F-Droid's LibreOffice Viewer APK,
 * which is pinned by version and SHA-256, and cached in the Gradle user home.
 * See lib/data/libreoffice_license.dart when updating it.
 */
abstract class AddLibreOffice : DefaultTask() {
    @get:Input abstract val apkName: Property<String>
    @get:Input abstract val sha256: Property<String>
    @get:Internal abstract val cacheDir: DirectoryProperty
    @get:OutputDirectory abstract val jniLibsDir: DirectoryProperty
    @get:OutputDirectory abstract val assetsDir: DirectoryProperty

    @TaskAction
    fun add() {
        val apk = verifiedApk()
        val jniLibs = jniLibsDir.get().asFile
        val assets = assetsDir.get().asFile
        listOf(jniLibs, assets).forEach {
            it.deleteRecursively()
            it.mkdirs()
        }

        var unpackBytes = 0L
        ZipFile(apk).use { zip ->
            for (entry in zip.entries()) {
                val name = entry.name
                if (entry.isDirectory) continue
                val target = when {
                    name.startsWith("lib/arm64-v8a/") && name.endsWith(".so") ->
                        jniLibs.resolve(name.removePrefix("lib/"))
                    // Toolbar icons, which aren't needed to convert files
                    name == "assets/share/config/images_colibre.zip" -> continue
                    listOf("program", "share", "unpack").any { name.startsWith("assets/$it/") } ->
                        assets.resolve(name.removePrefix("assets/"))
                    else -> continue
                }
                val root = if (name.startsWith("lib/")) jniLibs else assets
                check(target.canonicalFile.toPath().startsWith(root.canonicalFile.toPath())) {
                    "Unsafe path in ${apk.name}: $name"
                }
                target.parentFile.mkdirs()
                zip.getInputStream(entry).use { from ->
                    target.outputStream().use { from.copyTo(it) }
                }
                if (name.startsWith("assets/unpack/")) unpackBytes += target.length()
            }
        }
        check(unpackBytes > 0) { "${apk.name} doesn't contain the engine" }

        // Read by LibreOfficeEngine.kt
        assets.resolve("libreoffice_engine.properties")
            .writeText("sha256=${sha256.get()}\nunpackBytes=$unpackBytes\n")
    }

    /** Returns the cached APK, downloading it first if needed. */
    private fun verifiedApk(): File {
        val name = apkName.get()
        val apk = cacheDir.get().asFile.resolve(name)
        if (apk.exists()) {
            val actual = hash(apk)
            if (actual == sha256.get()) return apk
            apk.delete()
            throw GradleException("SHA-256 mismatch for the cached $name: $actual. It was deleted.")
        }

        apk.parentFile.mkdirs()
        val partial = File.createTempFile(name, ".part", apk.parentFile)
        try {
            try {
                download("https://f-droid.org/repo/$name", partial)
            } catch (e: java.io.FileNotFoundException) {
                // F-Droid moves old versions here
                download("https://f-droid.org/archive/$name", partial)
            }
            val actual = hash(partial)
            if (actual != sha256.get()) {
                throw GradleException("SHA-256 mismatch for the downloaded $name: $actual")
            }
            Files.move(partial.toPath(), apk.toPath(), REPLACE_EXISTING)
        } finally {
            partial.delete()
        }
        return apk
    }

    private fun download(url: String, target: File) {
        logger.lifecycle("Downloading $url")
        val connection = URI(url).toURL().openConnection()
        connection.connectTimeout = 30_000
        connection.readTimeout = 60_000
        connection.getInputStream().use { from ->
            target.outputStream().use { from.copyTo(it) }
        }
    }

    private fun hash(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { stream ->
            val buffer = ByteArray(1 shl 16)
            while (true) {
                val n = stream.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}

androidComponents.onVariants { variant ->
    val name = variant.name.replaceFirstChar { it.uppercase() }
    val addLibreOffice = tasks.register<AddLibreOffice>("add${name}LibreOffice") {
        apkName = "org.documentfoundation.libreoffice_139.apk"
        sha256 = "17f989dca2296b7293829e37062a28ba84203fa1ad7d3ff8dee60b57d486434c"
        cacheDir = gradle.gradleUserHomeDir.resolve("lo-apk")
    }
    variant.sources.jniLibs!!.addGeneratedSourceDirectory(addLibreOffice, AddLibreOffice::jniLibsDir)
    variant.sources.assets!!.addGeneratedSourceDirectory(addLibreOffice, AddLibreOffice::assetsDir)
}

val abiCodes = mapOf("armeabi-v7a" to 1, "arm64-v8a" to 2, "x86_64" to 3)
android.applicationVariants.configureEach {
    val variant = this
    variant.outputs.forEach { output ->
        val abiVersionCode = abiCodes[output.filters.find { it.filterType == "ABI" }?.identifier]
        if (abiVersionCode != null) {
            (output as ApkVariantOutputImpl).versionCodeOverride = variant.versionCode * 10 + abiVersionCode
        }
    }
}
