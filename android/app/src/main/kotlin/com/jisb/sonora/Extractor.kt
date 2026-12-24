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
import org.schabi.newpipe.extractor.Page
import org.schabi.newpipe.extractor.search.SearchExtractor
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.util.concurrent.ConcurrentHashMap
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
    fun audioUrl(id: String, quality: String = "high", patient: Boolean = true): String {
        init()
        // YouTube a veces responde LOGIN_REQUIRED ("no eres un bot") a una
        // IP y al rato no: se reintenta con espera antes de rendirse.
        var info: StreamInfo? = null
        var last: Exception? = null
        for (wait in if (patient) longArrayOf(0, 1500, 4000) else longArrayOf(0)) {
            if (wait > 0) Thread.sleep(wait)
            try {
                info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=$id")
                break
            } catch (e: Exception) {
                last = e
                val m = "${e.message}"
                if (!m.contains("LOGIN_REQUIRED") && !m.contains("not a bot")) throw e
            }
        }
        val audio = (info ?: throw last!!).audioStreams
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

    /** User-Agent que exige googlevideo según el cliente que generó la URL. */
    fun userAgentFor(url: String): String =
        if (YoutubeParsingHelper.isVisionOsStreamingUrl(url))
            YoutubeParsingHelper.getVisionOsUserAgent(null)
        else USER_AGENT

    private val idRe = Regex("[?&]v=([\\w-]{11})")
    private val searches = ConcurrentHashMap<String, Pair<SearchExtractor, Page?>>()

    private fun toMaps(items: List<*>): List<Map<String, Any>> =
        items.filterIsInstance<StreamInfoItem>().mapNotNull { s ->
            val id = idRe.find(s.url)?.groupValues?.get(1) ?: return@mapNotNull null
            mapOf(
                "id" to id,
                "title" to (s.name ?: ""),
                "artist" to (s.uploaderName ?: "").removeSuffix(" - Topic"),
                "d" to s.duration.coerceAtLeast(0L).toInt(),
            )
        }

    /** Búsqueda de canciones en YouTube Music. more=true pide la página siguiente. */
    fun search(query: String, more: Boolean): List<Map<String, Any>> {
        init()
        if (!more) {
            val ex = ServiceList.YouTube.getSearchExtractor(
                query, listOf(YoutubeSearchQueryHandlerFactory.MUSIC_SONGS), "",
            )
            ex.fetchPage()
            val page = ex.initialPage
            searches[query] = ex to page.nextPage
            return toMaps(page.items)
        }
        val (ex, next) = searches[query] ?: return emptyList()
        if (!Page.isValid(next)) return emptyList()
        val page = ex.getPage(next)
        searches[query] = ex to page.nextPage
        return toMaps(page.items)
    }

    /** Relacionados de un video (para la radio). */
    fun related(id: String): List<Map<String, Any>> {
        init()
        val info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=$id")
        return toMaps(info.relatedItems)
    }
}
