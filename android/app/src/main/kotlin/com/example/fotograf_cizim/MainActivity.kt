package com.example.fotograf_cizim

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var openCvBridge: OpenCvBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        openCvBridge?.close()
        openCvBridge = OpenCvBridge(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        openCvBridge?.close()
        openCvBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
