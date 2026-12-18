package com.jisb.sonora

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.view.KeyEvent
import android.widget.RemoteViews
import java.io.File

/** Widget de pantalla de inicio: portada, título y controles. */
class SonoraWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
    }

    companion object {
        private const val PREFS = "sonora_widget"

        /** Guarda lo que suena y redibuja todos los widgets. */
        fun update(context: Context, title: String, artist: String, playing: Boolean, art: String?) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title)
                .putString("artist", artist)
                .putBoolean("playing", playing)
                .putString("art", art)
                .apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, SonoraWidget::class.java))
            if (ids.isNotEmpty()) render(context, manager, ids)
        }

        private fun mediaButton(context: Context, code: Int, key: Int): PendingIntent {
            val intent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
                component = ComponentName(context, com.ryanheise.audioservice.MediaButtonReceiver::class.java)
                putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, key))
            }
            return PendingIntent.getBroadcast(
                context, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.sonora_widget)
            val title = p.getString("title", null)
            views.setTextViewText(R.id.widget_title, title ?: context.getString(R.string.widget_idle))
            views.setTextViewText(R.id.widget_artist, p.getString("artist", null) ?: "Sonora")
            views.setImageViewResource(
                R.id.widget_play,
                if (p.getBoolean("playing", false)) android.R.drawable.ic_media_pause
                else android.R.drawable.ic_media_play,
            )
            val art = p.getString("art", null)?.let { File(it) }
            val bmp = try {
                if (art != null && art.exists()) {
                    val o = BitmapFactory.Options().apply { inSampleSize = 2 }
                    BitmapFactory.decodeFile(art.path, o)
                } else null
            } catch (e: Throwable) { null }
            if (bmp != null) views.setImageViewBitmap(R.id.widget_art, bmp)
            else views.setImageViewResource(R.id.widget_art, R.mipmap.ic_launcher)

            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (open != null) {
                views.setOnClickPendingIntent(
                    R.id.widget_root,
                    PendingIntent.getActivity(
                        context, 0, open,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
            }
            views.setOnClickPendingIntent(R.id.widget_prev, mediaButton(context, 1, KeyEvent.KEYCODE_MEDIA_PREVIOUS))
            views.setOnClickPendingIntent(R.id.widget_play, mediaButton(context, 2, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE))
            views.setOnClickPendingIntent(R.id.widget_next, mediaButton(context, 3, KeyEvent.KEYCODE_MEDIA_NEXT))
            manager.updateAppWidget(ids, views)
        }
    }
}
