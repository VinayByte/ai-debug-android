plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
    application
}

application {
    mainClass = "dev.vinaybyte.debugandroid.MainKt"
    applicationDefaultJvmArgs = listOf(
        "--enable-native-access=ALL-UNNAMED"
    )
}

val versionFile = rootProject.file("version.txt")
val cliVersion = versionFile.readText().trim()

val generateVersionInfo by tasks.registering {
    val outputDir = layout.buildDirectory.dir("generated/source/version/main/kotlin/dev/vinaybyte/debugandroid/cli").get().asFile
    inputs.file(versionFile)
    outputs.dir(outputDir)
    doLast {
        outputDir.mkdirs()
        File(outputDir, "Version.kt").writeText("""
            package dev.vinaybyte.debugandroid.cli
            
            const val VERSION = "$cliVersion"
        """.trimIndent())
    }
}

sourceSets {
    main {
        kotlin.srcDir(generateVersionInfo)
        resources.srcDir(rootProject.file("skills/debug-android-cli"))
    }
}

dependencies {
    implementation(project(":core"))

    implementation(libs.kotlinx.serialization.json)
    implementation(libs.clikt)
    
    testImplementation(libs.junit.jupiter)
    testImplementation(libs.kotlin.test)
    testImplementation(libs.mockk)
}

tasks.test {
    useJUnitPlatform()
    System.getProperty("updateGoldenSchemas")?.let {
        systemProperty("updateGoldenSchemas", it)
    }
}

tasks.jar {
    manifest {
        attributes(
            "Main-Class" to "dev.vinaybyte.debugandroid.MainKt"
        )
    }
    
    from(sourceSets.main.get().output)
    
    dependsOn(configurations.runtimeClasspath)
    from({
        configurations.runtimeClasspath.get().filter { it.name.endsWith("jar") }.map { zipTree(it) }
    })
    
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
    archiveBaseName.set("debug-android")
    archiveVersion.set(cliVersion)
}
