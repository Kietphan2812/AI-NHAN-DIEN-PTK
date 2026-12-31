package com.kietphan.aiomniscanner.ai_omni_scanner

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import androidx.core.content.ContextCompat

class SosHomeWidgetProvider : AppWidgetProvider() {
  companion object {
    const val ACTION_WIDGET_SOS = "com.kietphan.aiomniscanner.WIDGET_SOS_ACTION"
    const val ACTION_WIDGET_PTK = "com.kietphan.aiomniscanner.WIDGET_PTK_ACTION"
  }

  override fun onUpdate(
    context: Context,
    appWidgetManager: AppWidgetManager,
    appWidgetIds: IntArray,
  ) {
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.sos_home_widget)

      val sosIntent = Intent(context, SosHomeWidgetProvider::class.java).apply {
        action = ACTION_WIDGET_SOS
      }
      val sosPi = PendingIntent.getBroadcast(
        context,
        101,
        sosIntent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )
      views.setOnClickPendingIntent(R.id.widget_btn_sos, sosPi)

      val ptkIntent = Intent(context, SosHomeWidgetProvider::class.java).apply {
        action = ACTION_WIDGET_PTK
      }
      val ptkPi = PendingIntent.getBroadcast(
        context,
        102,
        ptkIntent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
      )
      views.setOnClickPendingIntent(R.id.widget_btn_ptk, ptkPi)

      appWidgetManager.updateAppWidget(id, views)
    }
  }

  override fun onReceive(context: Context, intent: Intent) {
    super.onReceive(context, intent)
    when (intent.action) {
      ACTION_WIDGET_SOS -> {
        val svc = Intent(context, SosFloatingOverlayService::class.java).apply {
          action = SosFloatingOverlayService.ACTION_TRIGGER_SOS
        }
        ContextCompat.startForegroundService(context, svc)
      }
      ACTION_WIDGET_PTK -> {
        val svc = Intent(context, SosFloatingOverlayService::class.java).apply {
          action = SosFloatingOverlayService.ACTION_START_VOICE
        }
        ContextCompat.startForegroundService(context, svc)
      }
    }
  }
}
