import org.gradle.api.tasks.compile.JavaCompile
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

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

    // Selaraskan jvmTarget Kotlin dengan targetCompatibility Java setiap plugin
    // (mencegah error Java 11 vs Kotlin 21 pada plugin seperti tflite_flutter di AGP 9 / JDK 21)
    tasks.withType<KotlinCompile>().configureEach {
        val javaTaskName = name.replace("Kotlin", "JavaWithJavac")
        val javaTask = tasks.findByName(javaTaskName) as? JavaCompile
        val rawTarget = javaTask?.targetCompatibility
        if (rawTarget != null) {
            val normalized = if (rawTarget == "8") "1.8" else rawTarget
            compilerOptions {
                jvmTarget.set(JvmTarget.fromTarget(normalized))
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
