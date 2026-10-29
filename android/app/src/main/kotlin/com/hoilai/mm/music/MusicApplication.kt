package com.hoilai.mm.music

import android.app.Application
import android.content.Intent
import android.content.ServiceConnection
import android.media.AudioDeviceCallback
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log

/** Defers audio_service's eager MediaBrowser binding, not playback commands. */
class MusicApplication : Application() {
    private val audioBindings = StartupWorkGate<ServiceConnection>()
    private val handler = Handler(Looper.getMainLooper())
    private val releaseBindings = Runnable { audioBindings.release() }
    private val startedAt = SystemClock.uptimeMillis()
    private var waitingForActivityFrame = false

    override fun onCreate() {
        super.onCreate()
        // audio_session enumerates routes while attaching to Flutter. Warm the
        // process-wide AudioManager cache without blocking Activity creation.
        Thread({
            val callback = object : AudioDeviceCallback() {}
            var manager: AudioManager? = null
            try {
                manager = getSystemService(AUDIO_SERVICE) as AudioManager
                manager.registerAudioDeviceCallback(callback, handler)
            } catch (error: RuntimeException) {
                Log.d("MusicStartup", "audio route warmup unavailable", error)
            } finally {
                runCatching { manager?.unregisterAudioDeviceCallback(callback) }
            }
        }, "music-audio-warmup").start()
    }

    override fun bindService(service: Intent, connection: ServiceConnection, flags: Int): Boolean {
        if (Looper.myLooper() == Looper.getMainLooper() &&
            service.component?.className == "com.ryanheise.audioservice.AudioService" &&
            audioBindings.defer(connection) {
                Log.i("MusicStartup", "audio binding after first frame: ${SystemClock.uptimeMillis() - startedAt}ms")
                super.bindService(service, connection, flags)
            }
        ) {
            // A service-only launch has no Activity frame; it must still connect.
            handler.removeCallbacks(releaseBindings)
            if (!waitingForActivityFrame) handler.postDelayed(releaseBindings, 1500)
            return true
        }
        return super.bindService(service, connection, flags)
    }

    override fun unbindService(connection: ServiceConnection) {
        if (!audioBindings.cancel(connection)) super.unbindService(connection)
    }

    fun onFirstFlutterFrame() {
        waitingForActivityFrame = false
        Log.i("MusicStartup", "visible Flutter frame: ${SystemClock.uptimeMillis() - startedAt}ms")
        handler.removeCallbacks(releaseBindings)
        // Let Android present the current frame before creating MediaSession.
        handler.post(releaseBindings)
    }

    fun onUiLaunchStarted() {
        waitingForActivityFrame = true
        handler.removeCallbacks(releaseBindings)
    }

    fun onUiLaunchEnded() {
        if (waitingForActivityFrame) {
            waitingForActivityFrame = false
            handler.post(releaseBindings)
        }
    }
}
