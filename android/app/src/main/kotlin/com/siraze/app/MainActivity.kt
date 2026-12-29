package com.siraze.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Başka uygulamadan açılan EPUB'ları önbelleğe kopyalar ve Dart'a
 * (OpenedFilesService) verir. Okuma izni geçici olduğu için kopya hemen alınır.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val opened = mutableListOf<Map<String, String?>>()
    private val copier = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.siraze.app/opened_files",
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(opened.toList())
                    opened.clear()
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Yeniden kurulan etkinlik ve "son uygulamalar" aynı dosyayı bir daha verir.
        val replayed = savedInstanceState != null ||
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!replayed) receive(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        copier.shutdown()
        super.onDestroy()
    }

    private fun receive(intent: Intent) {
        val uri = intent.data ?: return
        if (intent.action != Intent.ACTION_VIEW || uri.scheme != "content") return
        copier.execute {
            val file = copy(uri)
            val entry = mapOf("name" to nameOf(uri), "path" to file?.path)
            runOnUiThread {
                opened.add(entry)
                channel?.invokeMethod("opened", null)
            }
        }
    }

    private fun copy(uri: Uri): File? {
        val target = File(File(cacheDir, "gelen"), "${UUID.randomUUID()}.epub")
        return try {
            target.parentFile?.mkdirs()
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { from -> target.outputStream().use { from.copyTo(it) } }
            target
        } catch (_: Exception) {
            target.delete()
            null
        }
    }

    private fun nameOf(uri: Uri): String? = try {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (_: Exception) {
        null
    }
}
