allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // Run after each plugin evaluates its own build.gradle so overrides stick
    afterEvaluate {
        if (project.name != "app") {
            project.extensions.findByType(com.android.build.gradle.LibraryExtension::class.java)?.let { lib ->
                if ((lib.compileSdk ?: 0) < 36) {
                    lib.compileSdk = 36
                }
            }
        }
    }

    // Align legacy plugin Java/Kotlin JVM targets (e.g. tflite_flutter 0.11.0 uses Java 1.8 vs Kotlin 21)
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        if (project.name != "app") {
            val javaTask = project.tasks.withType<JavaCompile>().firstOrNull()
            val compat = javaTask?.targetCompatibility
            if (compat == "1.8" || compat == "8") {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_1_8)
            } else if (compat == "11") {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
            } else if (compat == "17") {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
