package com.jisb.sonora

import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import java.util.concurrent.TimeUnit

const val USER_AGENT =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

private class OkDownloader : Downloader() {
    private val client = OkHttpClient.Builder()
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    override fun execute(request: Request): Response {
        val body = request.dataToSend()?.toRequestBody()
        val builder = okhttp3.Request.Builder()
            .url(request.url())
            .method(request.httpMethod(), body)
            .header("User-Agent", USER_AGENT)
        for ((name, values) in request.headers()) {
            builder.removeHeader(name)
            for (v in values) builder.addHeader(name, v)
        }
        client.newCall(builder.build()).execute().use { res ->
            if (res.code == 429) throw ReCaptchaException("reCaptcha", request.url())
            return Response(
                res.code,
                res.message,
                res.headers.toMultimap(),
                res.body?.string(),
                res.request.url.toString(),
            )
        }
    }
}

/** Obtiene la URL de audio con NewPipeExtractor. */
object Extractor {
    @Volatile private var ready = false

    private fun init() {
        if (!ready) synchronized(this) {
            if (!ready) {
                NewPipe.init(OkDownloader())
                ready = true
            }
        }
    }

    /** Devuelve la URL del mejor audio progresivo (m4a preferido). */
    fun audioUrl(id: String, quality: String = "high"): String {
        init()
        val info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=$id")
        val audio = info.audioStreams
            .filter { it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP && it.content.isNotEmpty() }
            .sortedWith(compareByDescending<org.schabi.newpipe.extractor.stream.AudioStream> {
                it.format?.suffix == "m4a"
            }.thenByDescending { it.averageBitrate })
        val byBitrate = audio.sortedByDescending { it.averageBitrate }
        val pick = when (quality) {
            "low" -> byBitrate.lastOrNull()
            "normal" -> byBitrate.firstOrNull { it.averageBitrate in 1..140 } ?: byBitrate.lastOrNull()
            else -> audio.firstOrNull()
        }
        return pick?.content
            ?: throw IllegalStateException("Sin audio para $id")
    }
}
