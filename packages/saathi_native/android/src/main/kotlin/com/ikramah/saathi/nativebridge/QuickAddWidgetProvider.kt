package com.ikramah.saathi.nativebridge

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews

/**
 * A one-tap "Add expense" button for the home screen. It opens Saathi on the Today
 * screen with the quick-add box focused. It shows no data, so it never needs updating.
 */
class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val open = launch?.let {
            it.action = Intent.ACTION_VIEW
            it.data = Uri.parse("saathi:///quick-add")
            PendingIntent.getActivity(
                context, 7901, it,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.saathi_quickadd_widget)
            if (open != null) views.setOnClickPendingIntent(R.id.saathi_quickadd_root, open)
            manager.updateAppWidget(id, views)
        }
    }
}
