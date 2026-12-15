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
    configurations.all {
        resolutionStrategy {
            force("androidx.test.espresso:espresso-core:3.6.1")
            force("androidx.test.espresso:espresso-idling-resource:3.6.1")
        }
    }
    plugins.withId("com.android.library") {
        val androidComponents = extensions.findByName("androidComponents")
        val finalizeDsl = androidComponents?.javaClass?.methods?.firstOrNull {
            it.name == "finalizeDsl" &&
                it.parameterCount == 1 &&
                it.parameterTypes[0] == org.gradle.api.Action::class.java
        }
        finalizeDsl?.invoke(
            androidComponents,
            org.gradle.api.Action<Any> {
                val ext = this
                val currentSdk = runCatching {
                    ext.javaClass.getMethod("getCompileSdk").invoke(ext) as? Int
                }.getOrNull()
                if (currentSdk == null || currentSdk < 36) {
                    runCatching {
                        ext.javaClass.getMethod("setCompileSdk", Int::class.javaObjectType)
                            .invoke(ext, 36)
                    }.onFailure {
                        runCatching {
                            ext.javaClass.getMethod("compileSdkVersion", Int::class.javaPrimitiveType)
                                .invoke(ext, 36)
                        }
                    }
                }
            },
        )
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
