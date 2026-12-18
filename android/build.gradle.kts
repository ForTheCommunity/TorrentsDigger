allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    // flutter_js/android/build.gradle: (set jvmTarget = 11 or compileOptions to 1.8,
    // and migrate to Built-in Kotlin)
    // • This is the right long-term fix (worth opening as a separate PR to abner/flutter_js later),
    // but doing it right now would bump the commit hash in pubspec.lock (forcing  to regenerate
    // flatpak/generated/sources/pubspec.json again) and mix an
    // unrelated Android change our Linux CMake PR (https://github.com/abner/flutter_js/pull/201).
    if (project.name == "flutter_js") {
        afterEvaluate {
            tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile>().configureEach {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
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
