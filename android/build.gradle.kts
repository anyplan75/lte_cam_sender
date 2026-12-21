allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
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

// 플러그인(:jni 등)이 Flutter 기본 NDK 28.2를 받아 디스크를 채우지 않도록 통일
subprojects {
    pluginManager.withPlugin("com.android.library") {
        extensions.findByName("android")?.let { ext ->
            try {
                val setNdk = ext.javaClass.methods.find { it.name == "setNdkVersion" && it.parameterTypes.size == 1 }
                setNdk?.invoke(ext, "26.1.10909125")
            } catch (_: Exception) {
            }
        }
    }
    pluginManager.withPlugin("com.android.application") {
        extensions.findByName("android")?.let { ext ->
            try {
                val setNdk = ext.javaClass.methods.find { it.name == "setNdkVersion" && it.parameterTypes.size == 1 }
                setNdk?.invoke(ext, "26.1.10909125")
            } catch (_: Exception) {
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
