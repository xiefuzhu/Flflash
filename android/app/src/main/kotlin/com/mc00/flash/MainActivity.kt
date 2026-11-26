package com.mc00.flash

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.UUID

class MainActivity : FlutterActivity() {
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var pendingCsvPayload: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            handleIncomingIntent(intent, isNewIntent = false)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, isNewIntent = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    CONSUME_INITIAL_CSV_METHOD -> {
                        val payload = pendingCsvPayload
                        pendingCsvPayload = null
                        result.success(payload)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME).also { channel ->
            channel.setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        eventSink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        eventSink = null
                    }
                },
            )
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun handleIncomingIntent(intent: Intent?, isNewIntent: Boolean) {
        if (intent == null || intent.getBooleanExtra(HANDLED_EXTRA_KEY, false)) {
            return
        }

        val payload = runCatching { extractCsvPayload(intent) }.getOrNull() ?: return
        intent.putExtra(HANDLED_EXTRA_KEY, true)

        val activeSink = eventSink
        if (isNewIntent && activeSink != null) {
            activeSink.success(payload)
        } else {
            pendingCsvPayload = payload
        }
    }

    private fun extractCsvPayload(intent: Intent): Map<String, String>? {
        val uri: Uri = when (intent.action) {
            Intent.ACTION_SEND -> extractSendStreamUri(intent)
            Intent.ACTION_VIEW -> intent.data
                ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            else -> null
        } ?: return null

        val scheme = uri.scheme?.lowercase(Locale.ROOT)
        if (scheme != "content" && scheme != "file") {
            return null
        }

        val queriedName = queryDisplayName(uri)
            ?: uri.lastPathSegment
                ?.substringAfterLast('/')
                ?.substringAfterLast('\\')

        val normalizedMime = (contentResolver.getType(uri) ?: intent.type)
            ?.substringBefore(';')
            ?.trim()
            ?.lowercase(Locale.ROOT)

        val hasCsvExtension = queriedName?.lowercase(Locale.ROOT)?.endsWith(".csv") == true ||
            uri.path?.lowercase(Locale.ROOT)?.endsWith(".csv") == true
        val hasCsvMime = normalizedMime != null && CSV_MIME_TYPES.contains(normalizedMime)

        if (!hasCsvExtension && !hasCsvMime) {
            return null
        }

        val safeDisplayName = sanitizeDisplayName(queriedName)
        val incomingDir = File(cacheDir, "incoming").apply { mkdirs() }
        pruneStaleIncomingFiles(incomingDir)

        val destFile = File(
            incomingDir,
            "${System.currentTimeMillis()}_${UUID.randomUUID().toString().take(8)}_$safeDisplayName",
        )

        val inputStream = if (scheme == "file") {
            val sourcePath = uri.path ?: return null
            val sourceFile = File(sourcePath)
            if (!sourceFile.isFile || !sourceFile.canRead()) {
                return null
            }
            val canonicalCachePrefix = "${cacheDir.canonicalPath}${File.separator}"
            if (sourceFile.canonicalPath.startsWith(canonicalCachePrefix)) {
                return mapOf(
                    "path" to sourceFile.absolutePath,
                    "displayName" to safeDisplayName,
                )
            }
            contentResolver.openInputStream(uri) ?: sourceFile.inputStream()
        } else {
            contentResolver.openInputStream(uri)
        } ?: return null

        inputStream.use { input ->
            destFile.outputStream().use { output ->
                input.copyTo(output)
                output.flush()
            }
        }

        return mapOf(
            "path" to destFile.absolutePath,
            "displayName" to safeDisplayName,
        )
    }

    private fun extractSendStreamUri(intent: Intent): Uri? {
        val streamUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        }
        if (streamUri != null) {
            return streamUri
        }
        val clip = intent.clipData
        if (clip != null && clip.itemCount > 0) {
            return clip.getItemAt(0)?.uri
        }
        return null
    }

    private fun queryDisplayName(uri: Uri): String? {
        if (uri.scheme?.lowercase(Locale.ROOT) != "content") {
            return null
        }
        return runCatching {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && !cursor.isNull(idx)) {
                        cursor.getString(idx)
                    } else {
                        null
                    }
                } else {
                    null
                }
            }
        }.getOrNull()
    }

    private fun sanitizeDisplayName(rawName: String?): String {
        val cleaned = (rawName ?: "")
            .trim()
            .replace(ILLEGAL_FILENAME_CHARS, "_")
            .trimEnd('.', ' ')

        val base = if (cleaned.isEmpty() || cleaned.all { it == '_' }) {
            "incoming.csv"
        } else if (cleaned.lowercase(Locale.ROOT).endsWith(".csv")) {
            cleaned
        } else {
            "$cleaned.csv"
        }
        return base
    }

    private fun pruneStaleIncomingFiles(incomingDir: File) {
        val cutoffMs = System.currentTimeMillis() - STALE_CACHE_TTL_MS
        incomingDir.listFiles()?.forEach { file ->
            if (file.isFile && file.lastModified() in 1 until cutoffMs) {
                runCatching { file.delete() }
            }
        }
    }

    companion object {
        private const val METHOD_CHANNEL_NAME = "com.mc00.flash/incoming_csv"
        private const val CONSUME_INITIAL_CSV_METHOD = "consumeInitialCsv"
        private const val EVENT_CHANNEL_NAME = "com.mc00.flash/incoming_csv_stream"
        private const val HANDLED_EXTRA_KEY = "com.mc00.flash.extra.CSV_INTENT_HANDLED"
        private const val STALE_CACHE_TTL_MS = 24L * 60L * 60L * 1000L

        private val ILLEGAL_FILENAME_CHARS = Regex("""[<>:"/\\|?*\u0000-\u001F]""")
        private val CSV_MIME_TYPES = setOf(
            "text/csv",
            "text/comma-separated-values",
            "application/csv",
            "text/x-csv",
            "application/x-csv",
        )
    }
}
