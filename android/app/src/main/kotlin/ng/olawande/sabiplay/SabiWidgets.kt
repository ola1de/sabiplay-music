package ng.olawande.sabiplay

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.widget.RemoteViews
import java.net.URL
import kotlin.concurrent.thread

private fun openIntent(context: Context, action: String, requestCode: Int): PendingIntent {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        putExtra("sabi_action", action)
    }
    return PendingIntent.getActivity(
        context, requestCode, intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
}

class NowPlayingWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) update(context, manager, id)
    }

    companion object {
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, NowPlayingWidget::class.java))
            for (id in ids) update(context, manager, id)
        }

        private fun update(context: Context, manager: AppWidgetManager, id: Int) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val title = prefs.getString("flutter.widget_title", null) ?: "SabiPlay Music"
            val artist = prefs.getString("flutter.widget_artist", null) ?: "Tap to play full songs"
            val playing = prefs.getBoolean("flutter.widget_playing", false)
            val artwork = prefs.getString("flutter.widget_artwork", null)
            val views = RemoteViews(context.packageName, R.layout.widget_now_playing)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_artist, artist)
            views.setImageViewResource(
                R.id.widget_play,
                if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play
            )
            views.setOnClickPendingIntent(R.id.widget_root, openIntent(context, "player", 10))
            views.setOnClickPendingIntent(R.id.widget_play, openIntent(context, "playpause", 11))
            views.setOnClickPendingIntent(R.id.widget_next, openIntent(context, "next", 12))
            views.setOnClickPendingIntent(R.id.widget_prev, openIntent(context, "prev", 13))
            manager.updateAppWidget(id, views)
            if (!artwork.isNullOrEmpty() && artwork.startsWith("http")) {
                thread {
                    try {
                        val bmp = URL(artwork).openStream().use { BitmapFactory.decodeStream(it) }
                        if (bmp != null) {
                            views.setImageViewBitmap(R.id.widget_artwork, bmp)
                            manager.updateAppWidget(id, views)
                        }
                    } catch (_: Exception) {
                    }
                }
            }
        }
    }
}

class ShortcutsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_shortcuts)
            views.setOnClickPendingIntent(R.id.widget_liked, openIntent(context, "liked", 20))
            views.setOnClickPendingIntent(R.id.widget_playlists, openIntent(context, "library", 21))
            views.setOnClickPendingIntent(R.id.widget_offline, openIntent(context, "offline", 22))
            manager.updateAppWidget(id, views)
        }
    }
}

class SearchWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_search)
            views.setOnClickPendingIntent(R.id.widget_search_root, openIntent(context, "search", 30))
            manager.updateAppWidget(id, views)
        }
    }
}
