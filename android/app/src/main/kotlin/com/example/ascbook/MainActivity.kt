package com.example.ascbook

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
  private var importChannel: MethodChannel? = null
  private val pendingImports = mutableListOf<String>()
  private var lastHandledIntent: Intent? = null
  private var handlerReady = false

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ascbook/power")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "setKeepAwake" -> {
            val enabled = call.arguments as? Boolean
            if (enabled == null) {
              result.error("bad_args", "Expected a boolean.", null)
              return@setMethodCallHandler
            }
            if (enabled) {
              window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
              window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            result.success(null)
          }
          "setReaderFullscreen" -> {
            val enabled = call.arguments as? Boolean
            if (enabled == null) {
              result.error("bad_args", "Expected a boolean.", null)
              return@setMethodCallHandler
            }
            setReaderFullscreen(enabled)
            result.success(null)
          }
          "getScreenBrightness" -> {
            val attrs = window.attributes
            val brightness = if (attrs.screenBrightness >= 0f) {
              attrs.screenBrightness
            } else {
              try {
                Settings.System.getInt(
                  contentResolver,
                  Settings.System.SCREEN_BRIGHTNESS,
                ) / 255f
              } catch (_: Exception) {
                0.5f
              }
            }
            result.success(brightness.coerceIn(0f, 1f).toDouble())
          }
          "setScreenBrightness" -> {
            val value = (call.arguments as? Number)?.toDouble()
            val attrs = window.attributes
            if (value == null) {
              attrs.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            } else {
              attrs.screenBrightness = value.toFloat().coerceIn(0.01f, 1f)
            }
            window.attributes = attrs
            result.success(null)
          }
          "getMediaVolume" -> {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            if (max <= 0) {
              result.success(null)
            } else {
              val current = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
              result.success((current.toDouble() / max).coerceIn(0.0, 1.0))
            }
          }
          "setMediaVolume" -> {
            val value = (call.arguments as? Number)?.toDouble()
            if (value == null) {
              result.error("bad_args", "Expected a number.", null)
              return@setMethodCallHandler
            }
            try {
              val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
              val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
              val target = (value.coerceIn(0.0, 1.0) * max).roundToInt().coerceIn(0, max)
              audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
              result.success(null)
            } catch (error: Exception) {
              result.error("audio_failed", error.message, null)
            }
          }
          else -> result.notImplemented()
        }
      }
    importChannel =
      MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ascbook/import")
    importChannel?.setMethodCallHandler { call, result ->
      if (call.method != "takePendingFiles") {
        result.notImplemented()
        return@setMethodCallHandler
      }
      result.success(pendingImports.toList())
      pendingImports.clear()
    }
    handlerReady = true
    handleIntent(intent)
  }

  private fun setReaderFullscreen(enabled: Boolean) {
    val window = this.window
    // Stay edge-to-edge so the reader background always fills behind the bars.
    WindowCompat.setDecorFitsSystemWindows(window, false)
    val controller = WindowCompat.getInsetsController(window, window.decorView)
    controller.systemBarsBehavior =
      WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
    if (enabled) {
      controller.hide(WindowInsetsCompat.Type.systemBars())
    } else {
      controller.show(WindowInsetsCompat.Type.systemBars())
    }
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    handleIntent(intent)
  }

  private fun handleIntent(intent: Intent?) {
    if (intent == null || intent == lastHandledIntent) return
    val action = intent.action
    if (action != Intent.ACTION_VIEW && action != Intent.ACTION_SEND) {
      return
    }
    val uri: Uri = if (action == Intent.ACTION_SEND) {
      @Suppress("DEPRECATION")
      intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri ?: return
    } else {
      intent.data ?: return
    }
    lastHandledIntent = intent
    val path = copyToCache(uri) ?: return
    if (handlerReady) {
      importChannel?.invokeMethod("openFiles", listOf(path))
    } else {
      pendingImports.add(path)
    }
  }

  private fun copyToCache(uri: Uri): String? {
    return try {
      val dir = File(cacheDir, "imports").apply { mkdirs() }
      val name = displayName(uri)
      val target = File(dir, "${System.currentTimeMillis()}-$name")
      contentResolver.openInputStream(uri)?.use { input ->
        target.outputStream().use { output -> input.copyTo(output) }
      } ?: return null
      target.absolutePath
    } catch (_: Exception) {
      null
    }
  }

  private fun displayName(uri: Uri): String {
    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
      ?.use { cursor ->
        if (cursor.moveToFirst()) {
          val name = cursor.getString(0)
          if (!name.isNullOrEmpty()) return name
        }
      }
    return uri.lastPathSegment?.substringAfterLast('/') ?: "book.bin"
  }
}
