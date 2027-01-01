package pl.miedza.miedza

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

/** The dates of the farm on the home screen, as last handed over by the app. */
class MiedzaWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
    }

    companion object {
        private const val PREFS = "widget"
        private const val KEY = "data"
        private const val SPAN = Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
        private val SOON = Color.parseColor("#FFFFD54F")
        private val LATER = Color.parseColor("#FFB7E4C7")

        fun store(context: Context, data: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putString(KEY, data).apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, MiedzaWidget::class.java),
            )
            draw(context, manager, ids)
        }

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val views = RemoteViews(context.packageName, R.layout.miedza_widget)
            val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY, null)
            if (saved != null) {
                try {
                    val data = JSONObject(saved)
                    views.setTextViewText(R.id.widget_title, data.getString("title"))
                    views.setTextViewText(R.id.widget_list, lines(data))
                } catch (e: Exception) {
                    views.setTextViewText(R.id.widget_title, "Miedza")
                }
            } else {
                views.setTextViewText(R.id.widget_title, "Miedza")
            }
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent(context, MainActivity::class.java)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context,
                    0,
                    open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            for (id in ids) manager.updateAppWidget(id, views)
        }

        /** Days are counted in UTC, where each of them has 24 hours. */
        private fun lines(data: JSONObject): CharSequence {
            val utc = TimeZone.getTimeZone("UTC")
            val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            format.timeZone = utc
            val now = Calendar.getInstance()
            val today = Calendar.getInstance(utc)
            today.clear()
            today.set(
                now.get(Calendar.YEAR),
                now.get(Calendar.MONTH),
                now.get(Calendar.DAY_OF_MONTH),
            )
            val items = data.getJSONArray("items")
            val out = SpannableStringBuilder()
            var shown = 0
            for (i in 0 until items.length()) {
                if (shown == 5) break
                val item = items.getJSONObject(i)
                val date = format.parse(item.getString("date")) ?: continue
                val days = ((date.time - today.timeInMillis) / 86400000L).toInt()
                val time = when {
                    days < 0 -> data.getString("late")
                    days == 0 -> data.getString("today")
                    days == 1 -> data.getString("tomorrow")
                    else -> data.getString("days").replace("#", days.toString())
                }
                // a low empty line keeps one date apart from the next
                if (shown > 0) {
                    val gap = out.length
                    out.append("\n \n")
                    out.setSpan(RelativeSizeSpan(0.4f), gap + 1, out.length, SPAN)
                }
                val from = out.length
                out.append("● $time")
                out.setSpan(StyleSpan(Typeface.BOLD), from, out.length, SPAN)
                out.setSpan(
                    ForegroundColorSpan(if (days <= 1) SOON else LATER),
                    from,
                    out.length,
                    SPAN,
                )
                out.append("\n").append(item.getString("text"))
                shown++
            }
            return if (shown == 0) data.getString("none") else out
        }
    }
}
