package com.chowdhuryelab.smashwell

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var feedback: FeedbackChannel? = null
    private var music: MusicChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EngineTestChannel(this).attach(messenger)
        val focus = GameFocus(AndroidAudio(applicationContext))
        feedback = FeedbackChannel(applicationContext, messenger, focus)
        music = MusicChannel(applicationContext, messenger, focus)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        feedback?.release()
        feedback = null
        music?.release()
        music = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
