package com.omarkhaled.masroufi

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import java.io.File
import org.json.JSONObject

/**
 * Home-screen widget: the categories and what is left in each. It renders a
 * snapshot the app writes whenever the budget changes, because a widget cannot
 * read the Flutter side directly.
 */
class BudgetWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { update(context, appWidgetManager, it) }
    }

    /** Resizing the widget must redraw it, not leave the old layout behind. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: android.os.Bundle,
    ) {
        update(context, appWidgetManager, appWidgetId)
    }

    override fun onEnabled(context: Context) {
        refreshAll(context)
    }

    companion object {
        private const val MAX_ROWS = 6
        private val COLOR_PRIMARY = Color.parseColor("#A8482A")
        private val COLOR_ERROR = Color.parseColor("#8C1D18")
        private val COLOR_TEXT = Color.parseColor("#2B2118")

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, BudgetWidgetProvider::class.java)
            )
            ids.forEach { update(context, manager, it) }
        }

        private fun update(
            context: Context,
            manager: AppWidgetManager,
            widgetId: Int,
        ) {
            val views = RemoteViews(context.packageName, R.layout.budget_widget)
            val file = File(context.filesDir, MainActivity.WIDGET_FILE)
            val snapshot = if (file.exists()) {
                runCatching { JSONObject(file.readText(Charsets.UTF_8)) }.getOrNull()
            } else {
                null
            }

            if (snapshot == null) {
                views.setTextViewText(R.id.widget_title, context.getString(R.string.app_name))
                views.setTextViewText(R.id.widget_month, "")
                views.setTextViewText(R.id.widget_total_label, "")
                views.setTextViewText(R.id.widget_total, context.getString(R.string.widget_empty))
                views.setTextColor(R.id.widget_total, COLOR_TEXT)
                for (i in 1..MAX_ROWS) views.setViewVisibility(rowId(i), View.GONE)
            } else {
                val rtl = snapshot.optInt("rtl", 1) == 1
                views.setInt(
                    R.id.widget_root,
                    "setLayoutDirection",
                    if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR,
                )
                views.setTextViewText(R.id.widget_title, snapshot.optString("title"))
                views.setTextViewText(R.id.widget_month, snapshot.optString("month"))
                views.setTextViewText(R.id.widget_total_label, snapshot.optString("totalLabel"))
                views.setTextViewText(R.id.widget_total, snapshot.optString("total"))
                views.setTextColor(
                    R.id.widget_total,
                    if (snapshot.optInt("totalOver") == 1) COLOR_ERROR else COLOR_PRIMARY,
                )
                val rows = snapshot.optJSONArray("rows")
                for (i in 1..MAX_ROWS) {
                    val index = i - 1
                    if (rows != null && index < rows.length()) {
                        val row = rows.getJSONObject(index)
                        views.setViewVisibility(rowId(i), View.VISIBLE)
                        views.setTextViewText(nameId(i), row.optString("n"))
                        views.setTextViewText(valueId(i), row.optString("v"))
                        views.setTextColor(
                            valueId(i),
                            if (row.optInt("o") == 1) COLOR_ERROR else COLOR_TEXT,
                        )
                    } else {
                        views.setViewVisibility(rowId(i), View.GONE)
                    }
                }
            }

            val intent = Intent(context, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            manager.updateAppWidget(widgetId, views)
        }

        private fun rowId(i: Int) = when (i) {
            1 -> R.id.row_1
            2 -> R.id.row_2
            3 -> R.id.row_3
            4 -> R.id.row_4
            5 -> R.id.row_5
            else -> R.id.row_6
        }

        private fun nameId(i: Int) = when (i) {
            1 -> R.id.name_1
            2 -> R.id.name_2
            3 -> R.id.name_3
            4 -> R.id.name_4
            5 -> R.id.name_5
            else -> R.id.name_6
        }

        private fun valueId(i: Int) = when (i) {
            1 -> R.id.value_1
            2 -> R.id.value_2
            3 -> R.id.value_3
            4 -> R.id.value_4
            5 -> R.id.value_5
            else -> R.id.value_6
        }
    }
}
