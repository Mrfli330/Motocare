package com.muhamadrafli.motocare

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
  override fun onCreate(savedInstanceState: android.os.Bundle?) {
    super.onCreate(savedInstanceState)
    android.util.Log.e("MainActivityDebug", "onCreate called")
    KeyCompatibilityProbe.probe(this)
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    DeviceRecoveryManager.create(this, flutterEngine.dartExecutor.binaryMessenger).register()
  }
}