package com.coffeeplatform.atlas_contribution_app

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Never selects a network voice or logs reading text. */
class ReadingSpeechChannel(private val activity: Activity, messenger: BinaryMessenger) : java.io.Closeable {
    private val channel = MethodChannel(messenger, "atlas.app/reading-speech")
    private val main = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var ready = false
    private var pending: MethodChannel.Result? = null
    private var session = 0
    private var generation = 0
    private var finalId: String? = null
    private var watchdog: Runnable? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "stop" -> { stop(); result.success(null) }
                "speak" -> {
                    stop()
                    val text = call.argument<String>("text") ?: ""
                    val requested = call.argument<Int>("session") ?: 0
                    if (text.isBlank() || text.length > 100000) { result.success("unavailable"); return@setMethodCallHandler }
                    session = requested
                    if (ready) speak(text, result) else {
                        // A stopped or superseded initialization cannot start stale speech.
                        engine?.shutdown(); engine = null
                        val token = ++generation
                        pending = result
                        val timeout = Runnable {
                            if (token == generation) { stop(); engine?.shutdown(); engine = null }
                        }
                        watchdog = timeout; main.postDelayed(timeout, 10000)
                        engine = TextToSpeech(activity.applicationContext) { status ->
                            main.post {
                                if (token != generation) return@post
                                watchdog?.let(main::removeCallbacks); watchdog = null
                                val response = pending ?: return@post
                                pending = null
                                ready = status == TextToSpeech.SUCCESS
                                if (ready) speak(text, response) else response.success("unavailable")
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    private fun speak(text: String, result: MethodChannel.Result) {
        val tts = engine ?: run { result.success("unavailable"); return }
        val voice = tts.voices?.filter {
            it.locale.language == "tr" && !it.isNetworkConnectionRequired &&
                !it.features.contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
        }?.maxByOrNull { it.quality }
        if (voice == null || tts.setVoice(voice) != TextToSpeech.SUCCESS) {
            result.success("missing_voice"); return
        }
        val current = session
        val token = generation
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) {}
            override fun onDone(id: String?) { main.post {
                if (token == generation && current == session && id == finalId) {
                    finalId = null; channel.invokeMethod("finished", current)
                }
            } }
            @Deprecated("Legacy callback required by Android")
            override fun onError(id: String?) { main.post {
                if (token == generation && current == session) {
                    tts.stop(); finalId = null; channel.invokeMethod("failed", current)
                }
            } }
        })
        // Queue bounded chunks, avoiding UTF-16 surrogate splits.
        val limit = minOf(TextToSpeech.getMaxSpeechInputLength() - 1, 3000)
        val chunks = mutableListOf<String>()
        var start = 0
        while (start < text.length) {
            var end = minOf(start + limit, text.length)
            if (end < text.length && Character.isHighSurrogate(text[end - 1])) end--
            if (end < text.length) {
                val space = text.lastIndexOf(' ', end - 1)
                if (space > start + limit / 2) end = space + 1
            }
            chunks.add(text.substring(start, end)); start = end
        }
        finalId = "$current-${chunks.lastIndex}"
        for ((index, chunk) in chunks.withIndex()) {
            if (tts.speak(chunk, if (index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD,
                    Bundle(), "$current-$index") != TextToSpeech.SUCCESS) {
                tts.stop(); finalId = null; result.success("unavailable"); return
            }
        }
        result.success("started")
    }
    fun stop() {
        generation++
        watchdog?.let(main::removeCallbacks); watchdog = null
        pending?.success("stopped"); pending = null
        finalId = null; engine?.stop()
    }
    override fun close() {
        stop(); ready = false; engine?.shutdown(); engine = null
        channel.setMethodCallHandler(null)
    }
}
