package com.shunshou.shunshou_ledger

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val createDocument = 7124
    private var pending: Pair<File, MethodChannel.Result>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // TextInputType.none does not ask the IME to focus FlutterView. Route
        // hardware keys there even when the amount is the first field opened.
        findViewById<View>(FlutterActivity.FLUTTER_VIEW_ID)?.requestFocus()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "shunshou/backup")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveCopy") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pending != null) {
                    result.error("busy", "正在另存文件", null)
                    return@setMethodCallHandler
                }
                try {
                    val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                    require(file.path.startsWith(filesDir.canonicalPath + File.separator + "backups-"))
                    require(file.isFile && file.length() > 0 && file.extension in setOf("json", "csv"))
                    val mime = if (file.extension == "csv") "text/csv" else "application/json"
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        writeCopy(file, result, mime, null)
                    } else {
                        pending = file to result
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mime
                            putExtra(Intent.EXTRA_TITLE, file.name)
                        }
                        startActivityForResult(intent, createDocument)
                    }
                } catch (e: Exception) {
                    pending = null
                    result.error("export", "无法另存，本地快照已保留", null)
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != createDocument) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (file, result) = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
        } else {
            writeCopy(file, result, null, uri)
        }
    }

    // Only publish a completely written copy. Never request broad storage access.
    private fun writeCopy(file: File, result: MethodChannel.Result, mime: String?, target: Uri?) {
        thread(name = "ledger-export") {
            var created: Uri? = null
            try {
                val resolver = contentResolver
                val destination = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, file.name)
                        put(MediaStore.MediaColumns.MIME_TYPE, mime)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Shunshou")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        ?.also { created = it } ?: throw IOException()
                } else {
                    requireNotNull(target)
                }
                val copied = resolver.openOutputStream(destination, "wt")?.use { output ->
                    file.inputStream().use { it.copyTo(output) }
                }
                if (copied != file.length()) throw IOException()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val published = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    if (resolver.update(destination, published, null, null) != 1) throw IOException()
                }
                val message = if (created == null) "已保存到所选位置" else "已另存到下载目录的 Shunshou 文件夹"
                runOnUiThread { result.success(message) }
            } catch (e: Exception) {
                created?.let { uri -> runCatching { contentResolver.delete(uri, null, null) } }
                runOnUiThread { result.error("export", "另存失败，本地快照已保留", null) }
            }
        }
    }
}
