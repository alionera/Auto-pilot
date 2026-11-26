plugins {
  id("com.android.application")
  id("org.jetbrains.kotlin.android")
}
android {
  namespace = "ai.venice.swarmgrid"
  compileSdk = 35
  defaultConfig {
    applicationId = "ai.venice.swarmgrid"
    minSdk = 29
    targetSdk = 35
    versionCode = 10
    versionName = "3.7"
  }
  buildTypes { release { isMinifyEnabled = false } }
  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }
  kotlinOptions { jvmTarget = "17" }
}
dependencies { implementation("androidx.appcompat:appcompat:1.7.0") }
