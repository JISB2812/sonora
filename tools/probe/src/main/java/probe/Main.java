package probe;

import java.util.*;
import java.util.concurrent.TimeUnit;
import okhttp3.*;
import org.schabi.newpipe.extractor.*;
import org.schabi.newpipe.extractor.downloader.Downloader;
import org.schabi.newpipe.extractor.downloader.Request;
import org.schabi.newpipe.extractor.downloader.Response;
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper;
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory;
import org.schabi.newpipe.extractor.stream.*;

/** Prueba en CI qué forma de pedir el audio acepta googlevideo. */
public class Main {
    static final String FF = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0";
    static final OkHttpClient http = new OkHttpClient.Builder()
            .readTimeout(20, TimeUnit.SECONDS).followRedirects(true).build();

    static class Dl extends Downloader {
        @Override public Response execute(Request r) throws java.io.IOException {
            byte[] data = r.dataToSend();
            okhttp3.Request.Builder b = new okhttp3.Request.Builder().url(r.url())
                    .method(r.httpMethod(), data == null ? null : RequestBody.create(data))
                    .header("User-Agent", FF);
            for (Map.Entry<String, List<String>> h : r.headers().entrySet()) {
                b.removeHeader(h.getKey());
                for (String v : h.getValue()) b.addHeader(h.getKey(), v);
            }
            try (okhttp3.Response res = http.newCall(b.build()).execute()) {
                return new Response(res.code(), res.message(), res.headers().toMultimap(),
                        res.body() == null ? null : res.body().string(), res.request().url().toString());
            }
        }
    }

    static List<String> out = new ArrayList<>();

    static String test(String name, String url, String ua, boolean post, boolean rangeParam) {
        try {
            String u = url + (rangeParam ? "&range=0-99999&rn=1" : "");
            okhttp3.Request.Builder b = new okhttp3.Request.Builder().url(u).header("User-Agent", ua);
            if (!rangeParam) b.header("Range", "bytes=0-99999");
            if (post) b.post(RequestBody.create(new byte[]{0x78, 0}));
            try (okhttp3.Response res = http.newCall(b.build()).execute()) {
                long n = res.body() == null ? 0 : res.body().bytes().length;
                return name + "=" + res.code() + "/" + n + "B";
            }
        } catch (Exception e) {
            return name + "=ERR " + e.getClass().getSimpleName();
        }
    }

    public static void main(String[] args) throws Exception {
        NewPipe.init(new Dl());
        List<String> ids = new ArrayList<>(List.of("ZeH27ur7mvM"));
        for (String q : List.of("Kiss Got Love For Sale", "Cristian Castro Por amarte asi", "Bad Bunny Monaco")) {
            try {
                var ex = ServiceList.YouTube.getSearchExtractor(q,
                        List.of(YoutubeSearchQueryHandlerFactory.MUSIC_SONGS), "");
                ex.fetchPage();
                var it = ex.getInitialPage().getItems().get(0);
                String id = it.getUrl().replaceAll(".*[?&]v=([\\w-]{11}).*", "$1");
                ids.add(id);
                out.add("search '" + q + "' -> " + id + " " + it.getName());
            } catch (Exception e) {
                out.add("search '" + q + "' ERR " + e);
            }
        }
        for (String id : ids) {
            try {
                StreamInfo info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=" + id);
                AudioStream a = info.getAudioStreams().stream()
                        .filter(s -> s.getDeliveryMethod() == DeliveryMethod.PROGRESSIVE_HTTP)
                        .max(Comparator.comparingInt(AudioStream::getAverageBitrate)).orElse(null);
                if (a == null) { out.add(id + ": sin progresivo; métodos=" +
                        info.getAudioStreams().stream().map(s -> s.getDeliveryMethod().name()).distinct().toList()); continue; }
                String url = a.getContent();
                String c = url.replaceAll(".*[?&]c=([A-Z_]+).*", "$1");
                String vua = YoutubeParsingHelper.getVisionOsUserAgent(null);
                out.add(id + " c=" + c + " itag=" + a.getItag() + " | "
                        + test("GET+Range+FF", url, FF, false, false) + " "
                        + test("GET+Range+VOS", url, vua, false, false) + " "
                        + test("GET+param+VOS", url, vua, false, true) + " "
                        + test("POST+param+VOS", url, vua, true, true) + " "
                        + test("POST+Range+VOS", url, vua, true, false));
            } catch (Exception e) {
                out.add(id + ": ERR " + e);
            }
        }
        for (String l : out) System.out.println("::notice title=probe::" + l.replace("\n", " "));
    }
}
