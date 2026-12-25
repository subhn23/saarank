package org.saarank.app

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Opening and saving through Android's document picker, which needs no permission. */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var saving: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A copy left over from an import that was interrupted.
        File(cacheDir, "import.dat").delete()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.saarank.app/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "filesDir" -> result.success(filesDir.absolutePath)
                    "pick" -> pick(result)
                    "save" -> save(
                        call.argument("name")!!,
                        call.argument("type")!!,
                        call.argument("bytes")!!,
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "A file is already being chosen.", null)
            return
        }
        pending = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*") // Providers label files inconsistently.
        startActivityForResult(intent, PICK)
    }

    private fun save(name: String, type: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "A file is already being chosen.", null)
            return
        }
        pending = result
        saving = bytes
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(type)
            .putExtra(Intent.EXTRA_TITLE, name)
        startActivityForResult(intent, SAVE)
    }

    private fun write(uri: Uri, bytes: ByteArray, result: MethodChannel.Result) {
        thread {
            try {
                contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
                runOnUiThread { result.success(true) }
            } catch (e: Exception) {
                runOnUiThread { result.error("write", "Could not save the file.", null) }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK && requestCode != SAVE) return
        val result = pending ?: return
        pending = null
        val bytes = saving
        saving = null
        val uri = data?.data
        if (requestCode == SAVE) {
            if (resultCode != RESULT_OK || uri == null || bytes == null) {
                result.success(false)
            } else {
                write(uri, bytes, result)
            }
            return
        }
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        thread {
            try {
                val copy = File(cacheDir, "import.dat")
                contentResolver.openInputStream(uri)!!.use { input ->
                    copy.outputStream().use { input.copyTo(it) }
                }
                val reply = mapOf("path" to copy.absolutePath, "name" to nameOf(uri))
                runOnUiThread { result.success(reply) }
            } catch (e: Exception) {
                runOnUiThread { result.error("read", "Could not read that file.", null) }
            }
        }
    }

    private fun nameOf(uri: Uri): String {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) return it.getString(0) }
        return "Dataset"
    }

    private companion object {
        const val PICK = 1
        const val SAVE = 2
    }
}
