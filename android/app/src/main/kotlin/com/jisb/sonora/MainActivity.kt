package com.jisb.sonora

import android.app.SearchManager
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.speech.RecognizerIntent
import android.os.Handler
import android.os.Looper
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    companion object {
        private var exo: ExoEngine? = null
        private var exoMessenger: Any? = null
    }

    private var multicastLock: WifiManager.MulticastLock? = null
    private val io = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())

    private fun formFactor(): String {
        val ui = getSystemService(Context.UI_MODE_SERVICE) as android.app.UiModeManager
        val pm = packageManager
        if (ui.currentModeType == android.content.res.Configuration.UI_MODE_TYPE_TELEVISION ||
            pm.hasSystemFeature("android.software.leanback") ||
            pm.hasSystemFeature("android.hardware.type.television")) return "tv"
        return if (resources.configuration.smallestScreenWidthDp >= 600) "tablet" else "phone"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // audio_service reutiliza el mismo motor de Flutter al recrear la
        // actividad: se conserva ExoPlayer para no cortar la música.
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        if (exo == null || exoMessenger !== messenger) {
            exo?.release()
            exo = ExoEngine(applicationContext, messenger)
            exoMessenger = messenger
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sonora/platform")
        channel!!.setMethodCallHandler { call, result ->
                when (call.method) {
                    // ABI principal, para descargar el APK correcto al actualizar.
                    "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a")
                    // Todas las ABI que el equipo ejecuta (una TV de 64 bits con
                    // sistema de 32 bits solo lista armeabi-v7a).
                    "abis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    // Tipo de equipo: tv, tablet o phone.
                    "formFactor" -> result.success(formFactor())
                    // Marca, para nombrar el equipo («TV TCL») en la red.
                    "brand" -> result.success(Build.MANUFACTURER ?: "")
                    // Salida de audio actual, para el ecualizador automático.
                    "outputType" -> result.success(outputType())
                    // Widget de pantalla de inicio.
                    "widget" -> {
                        SonoraWidget.update(
                            applicationContext,
                            call.argument<String>("title") ?: "",
                            call.argument<String>("artist") ?: "",
                            call.argument<Boolean>("playing") ?: false,
                            call.argument<String>("art"),
                        )
                        result.success(true)
                    }
                    // Dictado para buscar (plan 2 · 01.25): micrófono del control
                    // o del celular. Devuelve el texto o null si se cancela.
                    "listen" -> {
                        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            putExtra(RecognizerIntent.EXTRA_PROMPT, call.argument<String>("prompt") ?: "")
                            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                        }
                        if (i.resolveActivity(packageManager) == null) {
                            result.success(null)
                        } else {
                            listenResult?.success(null)
                            listenResult = result
                            @Suppress("DEPRECATION")
                            startActivityForResult(i, LISTEN_CODE)
                        }
                    }
                    // Bloqueo de capturas mientras se escribe un PIN (plan 2 · 09.30).
                    "secure" -> {
                        if (call.argument<Boolean>("on") == true) {
                            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    }
                    // Descargas automáticas: red medida (datos) y espacio libre.
                    "netInfo" -> {
                        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
                        result.success(
                            mapOf(
                                "metered" to cm.isActiveNetworkMetered,
                                "freeMb" to (filesDir.usableSpace / (1024 * 1024)).toInt(),
                            ),
                        )
                    }
                    // Batería y ahorro del sistema (plan 2 · 05.40).
                    "battery" -> {
                        val st = registerReceiver(
                            null, android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED),
                        )
                        val level = st?.getIntExtra("level", -1) ?: -1
                        val scale = st?.getIntExtra("scale", 100) ?: 100
                        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                        result.success(
                            mapOf(
                                "level" to if (level >= 0 && scale > 0) level * 100 / scale else null,
                                // Las TV no tienen batería: cuentan como enchufadas.
                                "charging" to ((st?.getIntExtra("plugged", 0) ?: 1) != 0 ||
                                    st?.getBooleanExtra("present", true) == false),
                                "saver" to pm.isPowerSaveMode,
                            ),
                        )
                    }
                    // Descargas pendientes, por si la app se cierra (plan 2 · 05.27).
                    "bgDownloads" -> {
                        DownloadWorker.lastBeat =
                            if (call.argument<Boolean>("alive") == false) 0L
                            else System.currentTimeMillis()
                        call.argument<Int>("pending")?.let {
                            DownloadWorker.schedule(
                                applicationContext, it,
                                call.argument<Boolean>("wifiOnly") ?: true,
                                (call.argument<Int>("delay") ?: 30).toLong(),
                            )
                        }
                        result.success(true)
                    }
                    // Modo auto: pantalla siempre encendida (plan 2 · 01.35).
                    "keepScreenOn" -> {
                        val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.argument<Boolean>("on") == true) window.addFlags(flag)
                        else window.clearFlags(flag)
                        result.success(true)
                    }
                    "canListen" -> result.success(
                        Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).resolveActivity(packageManager) != null
                    )
                    // Búsqueda por voz pendiente ("Ok Google, pon X en Sonora").
                    // Texto compartido pendiente (enlace de YouTube, etc.).
                    "sharedText" -> {
                        result.success(pendingShared)
                        pendingShared = null
                    }
                    "voiceQuery" -> {
                        result.success(pendingVoice)
                        pendingVoice = null
                    }
                    // Necesario en muchos dispositivos para recibir el descubrimiento UDP.
                    "multicastLock" -> {
                        if (multicastLock == null) {
                            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                            multicastLock = wifi.createMulticastLock("sonora-connect").apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                        }
                        result.success(true)
                    }
                    // URL de audio vía NewPipeExtractor (en segundo plano).
                    "audioUrl" -> {
                        val id = call.argument<String>("id")!!
                        val quality = call.argument<String>("quality") ?: "high"
                        io.execute {
                            try {
                                val patient = call.argument<Boolean>("patient") ?: true
                                val url = Extractor.audioUrl(id, quality, patient)
                                main.post { result.success(mapOf("url" to url, "ua" to Extractor.userAgentFor(url))) }
                            } catch (e: Throwable) {
                                main.post { result.error("extract", e.message ?: e.toString(), null) }
                            }
                        }
                    }
                    "search" -> {
                        val q = call.argument<String>("q")!!
                        val more = call.argument<Boolean>("more") ?: false
                        io.execute {
                            try {
                                val r = Extractor.search(q, more)
                                main.post { result.success(r) }
                            } catch (e: Throwable) {
                                main.post { result.error("search", e.message ?: e.toString(), null) }
                            }
                        }
                    }
                    "related" -> {
                        val id = call.argument<String>("id")!!
                        io.execute {
                            try {
                                val r = Extractor.related(id)
                                main.post { result.success(r) }
                            } catch (e: Throwable) {
                                main.post { result.error("related", e.message ?: e.toString(), null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun outputType(): String {
        val ui = getSystemService(Context.UI_MODE_SERVICE) as android.app.UiModeManager
        if (ui.currentModeType == android.content.res.Configuration.UI_MODE_TYPE_TELEVISION) return "tv"
        val am = getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        val types = am.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS).map { it.type }
        val phones = listOf(
            android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET,
            android.media.AudioDeviceInfo.TYPE_USB_HEADSET,
            android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            android.media.AudioDeviceInfo.TYPE_BLE_HEADSET,
        )
        if (types.any { it in phones }) return "headphones"
        return "speaker"
    }

    private var listenResult: MethodChannel.Result? = null
    private val LISTEN_CODE = 4711

    @Deprecated("API de resultados clásica; basta para el dictado")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != LISTEN_CODE) return
        val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        listenResult?.success(if (resultCode == RESULT_OK) text else null)
        listenResult = null
    }

    private var pendingVoice: String? = null
    private var channel: MethodChannel? = null

    private var pendingShared: String? = null

    private fun voiceFrom(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return
            pendingShared = text
            channel?.invokeMethod("shared", text)
            return
        }
        if (intent?.action != MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH) return
        val q = intent.getStringExtra(SearchManager.QUERY) ?: ""
        pendingVoice = q
        channel?.invokeMethod("voice", q)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        voiceFrom(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        voiceFrom(intent)
    }

    override fun onDestroy() {
        multicastLock?.release()
        super.onDestroy()
    }
}
