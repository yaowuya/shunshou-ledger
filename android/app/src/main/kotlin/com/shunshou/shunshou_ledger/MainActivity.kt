package com.shunshou.shunshou_ledger

import android.app.Activity
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.view.View
import androidx.core.content.FileProvider
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val baidu by lazy { BaiduLogin(this, metaData?.getString("BaiduRedirectHost")) }
    private val createDocument = 7124
    private var pending: Pair<File, MethodChannel.Result>? = null
    private var pendingShare: MethodChannel.Result? = null
    private val jsonName = Regex(
        """(?!(?:con|prn|aux|nul|com\p{N}|lpt\p{N})\.)[\p{L}\p{N}_-]+(?: [\p{L}\p{N}_-]+)*\.json""",
        RegexOption.IGNORE_CASE,
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        // No pending OAuth state can survive process death. Never route a token as a page URL.
        if (baidu.isCallback(intent.data)) intent.data = null
        super.onCreate(savedInstanceState)
        // TextInputType.none does not ask the IME to focus FlutterView. Route
        // hardware keys there even when the amount is the first field opened.
        findViewById<View>(FlutterActivity.FLUTTER_VIEW_ID)?.requestFocus()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        baidu.register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "shunshou/backup")
            .setMethodCallHandler { call, result ->
                if (call.method == "shareBackup") {
                    shareBackup((call.arguments as? Map<*, *>)?.get("path") as? String, result)
                    return@setMethodCallHandler
                }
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

    override fun onNewIntent(intent: Intent) {
        if (baidu.isCallback(intent.data)) {
            val link = intent.dataString
            intent.data = null
            if (intent.action == Intent.ACTION_VIEW) baidu.receive(link)
            return
        }
        super.onNewIntent(intent)
    }

    override fun onDestroy() {
        baidu.cancel()
        super.onDestroy()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        if (!hasFocus) cancelPendingShare()
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) baidu.resume()
    }

    override fun onPause() {
        cancelPendingShare()
        super.onPause()
    }

    private fun cancelPendingShare() {
        pendingShare?.success(false)
        pendingShare = null
    }

    private fun shareBackup(path: String?, result: MethodChannel.Result) {
        if (pendingShare != null || pending != null) {
            result.error("busy", "正在处理备份文件", null)
            return
        }
        if (isFinishing || !hasWindowFocus() || lifecycle.currentState != Lifecycle.State.RESUMED) {
            result.success(false)
            return
        }
        pendingShare = result
        thread(name = "ledger-share") {
            val prepared = runCatching { prepareShare(requireNotNull(path)) }
            runOnUiThread {
                if (pendingShare !== result) return@runOnUiThread
                pendingShare = null
                if (isFinishing || !hasWindowFocus() || lifecycle.currentState != Lifecycle.State.RESUMED) {
                    result.success(false)
                    return@runOnUiThread
                }
                try {
                    val uri = prepared.getOrThrow()
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "application/json"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newRawUri("备份", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(send, "选择百度网盘或夸克网盘"))
                } catch (_: Exception) {
                    result.error("share", "无法分享，请先另存再从网盘上传", null)
                    return@runOnUiThread
                }
                // ACTION_SEND confirms launch only. The client controls saving and uploading.
                result.success(true)
            }
        }
    }

    private fun prepareShare(path: String): Uri {
        // Match BackupFiles.snapshot's manual directory, createTemp slot and safe JSON name.
        val prefix = filesDir.path + File.separator
        require(path.startsWith(prefix))
        val relative = path.removePrefix(prefix)
        val parts = relative.split('/')
        require(parts.size == 3 && jsonName.matches(parts[2]))
        require(parts[0].matches(Regex("backups-(?:[0-9a-f]{2})+")))
        require(parts[1].matches(Regex("[0-9]+-[A-Za-z0-9_-]+")))
        val source = File(filesDir.canonicalFile, relative)
        require(source.canonicalFile == source && source.isFile)
        val size = source.length()
        require(size > 0)

        val root = File(cacheDir.canonicalFile, "backup-share")
        check(root.mkdir() || OsConstants.S_ISDIR(Os.lstat(root.path).st_mode))
        pruneShares(root)
        val slot = File(root, UUID.randomUUID().toString().replace("-", ""))
        check(slot.mkdir())
        val copy = File(slot, source.name)
        try {
            source.copyTo(copy)
            check(copy.length() == size)
            return FileProvider.getUriForFile(this, "$packageName.backup.share", copy)
        } catch (e: Exception) {
            copy.delete()
            slot.delete()
            throw e
        }
    }

    // Receivers may read later. Only prune our own old slots on the next manual share.
    private fun pruneShares(root: File) {
        val cutoff = System.currentTimeMillis() / 1000 - TimeUnit.DAYS.toSeconds(1)
        val slotName = Regex("[0-9a-f]{32}")
        for (slot in root.listFiles().orEmpty()) {
            if (!slotName.matches(slot.name)) continue
            try {
                val dir = Os.lstat(slot.path)
                if (!OsConstants.S_ISDIR(dir.st_mode) || dir.st_mtime !in 1L until cutoff) continue
                val contents = slot.listFiles() ?: continue
                if (contents.isNotEmpty()) {
                    val copy = contents.singleOrNull() ?: continue
                    if (!jsonName.matches(copy.name)) continue
                    val file = Os.lstat(copy.path)
                    if (!OsConstants.S_ISREG(file.st_mode) || file.st_mtime !in 1L until cutoff) continue
                    copy.delete()
                }
                slot.delete()
            } catch (_: ErrnoException) {
                // Android can evict cache entries during the scan.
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
