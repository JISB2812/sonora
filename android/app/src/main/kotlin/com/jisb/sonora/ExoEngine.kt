package com.jisb.sonora

import android.content.Context
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.log10
import kotlin.math.roundToInt

/**
 * Motor de audio ExoPlayer (Media3) para Android (plan 2 · 05.21).
 *
 * Lo usa lib/core/engine.dart → ExoEngine. Reproduce la misma URL que mpv
 * (normalmente el proxy local 127.0.0.1, que ya pide a YouTube como la app
 * NewPipe) con el búfer y los reintentos de ExoPlayer. Volumen hasta +6 dB
 * con LoudnessEnhancer y ecualizador del sistema (audiofx).
 */
class ExoEngine(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "sonora/exo")
    private val events = EventChannel(messenger, "sonora/exo/events")
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    private var player: ExoPlayer? = null
    private var eq: Equalizer? = null
    private var boost: LoudnessEnhancer? = null
    private var pendingGains: List<Double>? = null
    private var boostMb = 0
    private var rate = 1f
    private var pitch = 1f

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    private fun send(type: String, value: Any?) {
        main.post { sink?.success(mapOf("t" to type, "v" to value)) }
    }

    private val ticker = object : Runnable {
        override fun run() {
            val p = player ?: return
            if (p.isPlaying) {
                send("pos", p.currentPosition)
                send("buf", p.bufferedPosition)
            }
            main.postDelayed(this, 250)
        }
    }

    private fun ensure(): ExoPlayer {
        player?.let { return it }
        val load = DefaultLoadControl.Builder()
            // Búfer amplio: la TV y redes lentas cortan menos.
            .setBufferDurationsMs(30_000, 120_000, 1_500, 3_000)
            .build()
        val p = ExoPlayer.Builder(context)
            .setLoadControl(load)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                    .build(),
                // El foco de audio lo maneja audio_service.
                false,
            )
            // Con la pantalla apagada la CPU y el Wi-Fi siguen mientras suena.
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()
        p.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                send("playing", isPlaying)
                if (isPlaying) send("pos", p.currentPosition)
            }

            override fun onPlaybackStateChanged(state: Int) {
                send("buffering", state == Player.STATE_BUFFERING)
                if (state == Player.STATE_READY && p.duration != C.TIME_UNSET) {
                    send("dur", p.duration)
                }
                if (state == Player.STATE_ENDED) send("completed", true)
            }

            override fun onPlayerError(error: PlaybackException) {
                send("error", "exo: ${error.errorCodeName}: ${error.message}")
            }

            override fun onAudioSessionIdChanged(audioSessionId: Int) {
                attachEffects(audioSessionId)
            }
        })
        player = p
        // El aviso de sesión llega solo si cambia: la primera se toma acá (sin
        // esto el ecualizador y el volumen extra no hacían nada).
        attachEffects(p.audioSessionId)
        main.post(ticker)
        return p
    }

    private fun attachEffects(session: Int) {
        try {
            eq?.release()
            boost?.release()
            if (session == C.AUDIO_SESSION_ID_UNSET) return
            eq = Equalizer(0, session)
            boost = LoudnessEnhancer(session)
            applyBoost()
            pendingGains?.let { applyGains(it) }
        } catch (e: Throwable) {
            // Hay TV sin ecualizador del sistema: suena igual, sin efectos.
            send("log", "efecto no disponible: ${e.message}")
            eq = null
            boost = null
        }
    }

    private fun applyBoost() {
        try {
            boost?.setTargetGain(boostMb)
            boost?.enabled = boostMb > 0
        } catch (_: Throwable) {
        }
    }

    private fun applyGains(gains: List<Double>) {
        pendingGains = gains
        val e = eq ?: return
        try {
            val range = e.bandLevelRange // milibeles [min, max]
            for (i in 0 until e.numberOfBands.toInt()) {
                val g = gains.getOrElse(i) { 0.0 }
                val mb = (g * 100).roundToInt().coerceIn(range[0].toInt(), range[1].toInt())
                e.setBandLevel(i.toShort(), mb.toShort())
            }
            e.enabled = gains.any { it != 0.0 }
        } catch (_: Throwable) {
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "init" -> { ensure(); result.success(null) }
                "open" -> {
                    val p = ensure()
                    val url = call.argument<String>("url")!!
                    @Suppress("UNCHECKED_CAST")
                    val headers = (call.argument<Map<String, String>>("headers") ?: emptyMap())
                    val http = DefaultHttpDataSource.Factory()
                        .setAllowCrossProtocolRedirects(true)
                        .setConnectTimeoutMs(12_000)
                        .setReadTimeoutMs(15_000)
                        .setDefaultRequestProperties(headers)
                    headers["User-Agent"]?.let { http.setUserAgent(it) }
                    val factory = DefaultMediaSourceFactory(DefaultDataSource.Factory(context, http))
                    p.setMediaSource(factory.createMediaSource(MediaItem.fromUri(Uri.parse(url))))
                    p.playbackParameters = PlaybackParameters(rate, pitch)
                    p.prepare()
                    p.playWhenReady = call.argument<Boolean>("play") ?: true
                    result.success(null)
                }
                "play" -> { ensure().play(); result.success(null) }
                "pause" -> { player?.pause(); result.success(null) }
                "stop" -> { player?.stop(); result.success(null) }
                "seek" -> {
                    val ms = (call.argument<Number>("ms") ?: 0).toLong()
                    player?.seekTo(ms)
                    send("pos", ms)
                    result.success(null)
                }
                "volume" -> {
                    // Escala mpv: 100 = normal, 200 = +6 dB.
                    val v = (call.argument<Number>("v") ?: 100).toDouble()
                    ensure().volume = (v / 100).coerceIn(0.0, 1.0).toFloat()
                    boostMb = if (v > 100) (2000 * log10(v / 100)).roundToInt() else 0
                    applyBoost()
                    result.success(null)
                }
                "rate" -> {
                    rate = (call.argument<Number>("v") ?: 1).toFloat()
                    player?.playbackParameters = PlaybackParameters(rate, pitch)
                    result.success(null)
                }
                "pitch" -> {
                    pitch = (call.argument<Number>("v") ?: 1).toFloat()
                    player?.playbackParameters = PlaybackParameters(rate, pitch)
                    result.success(null)
                }
                "hasEffects" -> { ensure(); result.success(eq != null) }
                "eqCenters" -> {
                    ensure()
                    val e = eq
                    if (e == null) {
                        result.success(listOf(60.0, 230.0, 910.0, 3600.0, 14000.0))
                    } else {
                        result.success((0 until e.numberOfBands.toInt()).map {
                            e.getCenterFreq(it.toShort()) / 1000.0
                        })
                    }
                }
                "eq" -> {
                    @Suppress("UNCHECKED_CAST")
                    val g = (call.argument<List<Number>>("gains") ?: emptyList()).map { it.toDouble() }
                    applyGains(g)
                    result.success(null)
                }
                "dispose" -> { release(); result.success(null) }
                else -> result.notImplemented()
            }
        } catch (e: Throwable) {
            result.error("exo", e.message, null)
        }
    }

    fun release() {
        main.removeCallbacks(ticker)
        try { eq?.release() } catch (_: Throwable) {}
        try { boost?.release() } catch (_: Throwable) {}
        eq = null
        boost = null
        player?.release()
        player = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }
}
