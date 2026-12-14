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
}
subprojects {
    project.evaluationDependsOn(":app")
}

// The Android lint task crashes on the Firebase plugins with this toolchain
// (a NoSuchMethodError inside lint's own JavaDoc parser), and it runs as part of
// a release build. Turning it off keeps release builds working; `flutter
// analyze` still covers the Dart side.
subprojects {
    tasks.matching { it.name.startsWith("lint") }.configureEach { enabled = false }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
