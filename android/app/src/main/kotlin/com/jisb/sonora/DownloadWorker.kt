package com.jisb.sonora

import android.content.Context
import android.content.pm.ApplicationInfo
import android.net.ConnectivityManager
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.TimeUnit

/**
 * Descargas con la app cerrada (plan 2 · 05.27).
 *
 * Sonora anota lo que falta en downloads/queue.json. Mientras la app está viva
 * descarga ella y este trabajo solo evita que Android congele el proceso; si
 * la app se cerró, sigue él. Al volver a abrir, Sonora suma los archivos
 * terminados a la biblioteca.
 */
class DownloadWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    companion object {
        private const val WORK = "sonora-descargas"
        private const val TAG = "SonoraDescargas"
        private const val CHUNK = 1024 * 1024L

        /** Última señal de vida de la app (ms). Sin señales por un minuto, está cerrada. */
        @Volatile var lastBeat = 0L
        private var lastWifiOnly: Boolean? = null
        private fun appAlive() = System.currentTimeMillis() - lastBeat < 60_000

        fun schedule(context: Context, pending: Int, wifiOnly: Boolean, delaySec: Long) {
            val wm = WorkManager.getInstance(context)
            if (pending == 0) {
                wm.cancelUniqueWork(WORK)
                return
            }
            val req = OneTimeWorkRequest.Builder(DownloadWorker::class.java)
                .setInitialDelay(delaySec, TimeUnit.SECONDS)
                .setBackoffCriteria(BackoffPolicy.LINEAR, 60, TimeUnit.SECONDS)
                .setConstraints(
                    Constraints.Builder()
                        .setRequiredNetworkType(
                            if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED,
                        )
                        .setRequiresBatteryNotLow(delaySec > 0)
                        .setRequiresStorageNotLow(delaySec > 0)
                        .build(),
                )
                .build()
            // El que ya está en marcha sirve (vuelve a leer la lista), salvo que
            // haya cambiado qué red puede usar.
            val same = lastWifiOnly == wifiOnly && delaySec > 0
            lastWifiOnly = wifiOnly
            wm.enqueueUniqueWork(
                WORK, if (same) ExistingWorkPolicy.KEEP else ExistingWorkPolicy.REPLACE, req,
            )
        }
    }

    private class Item(
        val id: String, val quality: String, val auto: Boolean, val url: String?,
    )

    private val http = OkHttpClient.Builder()
        .followRedirects(true)
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()
    private val dir = File(context.filesDir, "downloads")
    private val until = System.currentTimeMillis() + 9 * 60_000

    private fun queue(): Pair<Boolean, List<Item>> = try {
        val j = JSONObject(File(dir, "queue.json").readText())
        val debug = applicationContext.applicationInfo.flags and
            ApplicationInfo.FLAG_DEBUGGABLE != 0
        val l = j.getJSONArray("items")
        j.optBoolean("wifi", true) to (0 until l.length()).map {
            val o = l.getJSONObject(it)
            Item(
                o.getJSONObject("t").getString("id"),
                o.optString("q", "high"),
                o.optBoolean("auto"),
                // Solo para la prueba en emulador, donde YouTube no responde.
                if (debug && o.has("u")) o.getString("u") else null,
            )
        }
    } catch (e: Exception) {
        true to emptyList()
    }

    private fun done(id: String) =
        File(dir, "$id.m4a").exists() || File(dir, "$id.webm").exists()

    private fun metered(): Boolean =
        (applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager)
            .isActiveNetworkMetered

    override fun doWork(): Result {
        // La app está viva: descarga ella, acá solo se mantiene el proceso.
        while (appAlive()) {
            if (isStopped || System.currentTimeMillis() > until) return Result.retry()
            Thread.sleep(5_000)
        }
        var failed = 0
        val seen = HashSet<String>()
        while (failed < 3) {
            val (wifiOnly, items) = queue()
            val item = items.firstOrNull { it.id !in seen && !done(it.id) } ?: break
            seen.add(item.id)
            if (isStopped || appAlive() || System.currentTimeMillis() > until) return Result.retry()
            if (item.auto && wifiOnly && metered()) continue
            try {
                fetch(item)
                Log.i(TAG, "lista ${item.id}")
            } catch (e: Exception) {
                Log.w(TAG, "falló ${item.id}: ${e.message}")
                failed++
                // Con 3 fallas se corta: insistir enseguida con YouTube empeora.
            }
        }
        return if (failed == 0) Result.success()
        else if (runAttemptCount < 6) Result.retry()
        else Result.failure()
    }

    private fun fetch(item: Item) {
        val url = item.url ?: Extractor.audioUrl(item.id, item.quality)
        val ua = if (item.url != null) USER_AGENT else Extractor.userAgentFor(url)
        val clen = Regex("[?&]clen=(\\d+)").find(url)?.groupValues?.get(1)?.toLong()
            ?: throw IllegalStateException("sin tamaño")
        val part = File(dir, "${item.id}.bg.part")
        var ext: String? = null
        FileOutputStream(part).use { out ->
            var pos = 0L
            while (pos < clen) {
                if (isStopped || appAlive()) throw InterruptedException("volvió la app")
                val b = block(url, ua, pos, minOf(pos + CHUNK, clen) - 1)
                if (pos == 0L) ext = kind(b) ?: throw IllegalStateException("no es audio")
                out.write(b)
                pos += b.size
            }
            out.fd.sync()
        }
        if (part.length() != clen) {
            part.delete()
            throw IllegalStateException("incompleta")
        }
        if (!part.renameTo(File(dir, "${item.id}.$ext"))) throw IllegalStateException("no se pudo guardar")
    }

    /** Un tramo, pedido como lo hace la app NewPipe (ver audio_proxy.dart). */
    private fun block(url: String, ua: String, from: Long, to: Long): ByteArray {
        var last: Exception? = null
        for (attempt in 0 until 3) {
            if (attempt > 0) Thread.sleep(1_000L * attempt)
            for (post in booleanArrayOf(true, false)) {
                try {
                    val b = Request.Builder()
                        .url("$url&range=$from-$to&rn=${from / CHUNK + 1}")
                        .header("User-Agent", ua)
                        .header("Accept-Encoding", "identity")
                    if (post) b.post(byteArrayOf(0x78, 0).toRequestBody())
                    http.newCall(b.build()).execute().use { r ->
                        if (r.code !in 200..299) throw IllegalStateException("HTTP ${r.code}")
                        val body = r.body?.bytes() ?: ByteArray(0)
                        if (body.isEmpty() || body.size > to - from + 1) {
                            throw IllegalStateException("tramo de ${body.size} B")
                        }
                        return body
                    }
                } catch (e: Exception) {
                    last = e
                }
            }
        }
        throw last!!
    }

    private fun kind(b: ByteArray): String? = when {
        b.size < 12 -> null
        String(b, 4, 4, Charsets.US_ASCII) == "ftyp" -> "m4a"
        b[0] == 0x1A.toByte() && b[1] == 0x45.toByte() -> "webm"
        else -> null
    }
}
