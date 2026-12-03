package com.example.umusic

import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.media.MediaScannerConnection
import android.os.Build
import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val channelName = "com.example.umusic/media"
    private val deleteRequestCode = 4242
    private var pendingDelete: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deleteAudio" -> {
                        val id = call.argument<Number>("id")?.toLong()
                        if (id == null) {
                            result.error("BAD_ARGS", "Falta el id", null)
                        } else {
                            deleteAudio(id, result)
                        }
                    }
                    "scanFile" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("BAD_ARGS", "Falta la ruta", null)
                        } else {
                            // Android vuelve a leer las etiquetas del archivo
                            MediaScannerConnection.scanFile(
                                applicationContext,
                                arrayOf(path),
                                null
                            ) { _, _ ->
                                runOnUiThread { result.success(true) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun deleteAudio(id: Long, result: MethodChannel.Result) {
        val uri = ContentUris.withAppendedId(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            id
        )
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                // Android 11+: el sistema le pide permiso al usuario y borra el archivo
                pendingDelete?.success(false)
                pendingDelete = result
                val request = MediaStore.createDeleteRequest(contentResolver, listOf(uri))
                startIntentSenderForResult(
                    request.intentSender,
                    deleteRequestCode,
                    null,
                    0,
                    0,
                    0
                )
            } else {
                val rows = contentResolver.delete(uri, null, null)
                result.success(rows > 0)
            }
        } catch (e: Exception) {
            pendingDelete = null
            result.error("DELETE_FAILED", e.message, null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == deleteRequestCode) {
            pendingDelete?.success(resultCode == Activity.RESULT_OK)
            pendingDelete = null
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    @Suppress("DEPRECATION")
    private fun requestHighRefreshRate() {
        val display = windowManager.defaultDisplay
        val current = display.mode
        // Entre los modos con la misma resolución, elige el de mayor frecuencia
        val best = display.supportedModes
            .filter {
                it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return
        val params = window.attributes
        params.preferredDisplayModeId = best.modeId
        window.attributes = params
    }
}