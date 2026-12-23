package com.chowdhuryelab.smashwell

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var feedback: FeedbackChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EngineTestChannel(this).attach(messenger)
        feedback = FeedbackChannel(applicationContext, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        feedback?.release()
        feedback = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
