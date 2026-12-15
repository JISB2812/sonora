package com.jisb.sonora

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private var multicastLock: WifiManager.MulticastLock? = null
    private val io = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sonora/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // ABI principal, para descargar el APK correcto al actualizar.
                    "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a")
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
                                val url = Extractor.audioUrl(id, quality)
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

    override fun onDestroy() {
        multicastLock?.release()
        super.onDestroy()
    }
}
