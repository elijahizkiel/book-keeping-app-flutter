package com.bookkeeping.app.bookkeeping_app

import android.app.DownloadManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.bookkeeping.app/document_opener"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openDocument" -> {
                        val path = call.argument<String>("path")
                        val mimeType = call.argument<String>("mimeType")
                        handleOpenDocument(path, mimeType, result)
                    }
                    "showInFolder" -> {
                        val path = call.argument<String>("path")
                        val folderPath = call.argument<String>("folderPath")
                        handleShowInFolder(path, folderPath, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleOpenDocument(
        path: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        if (path.isNullOrBlank()) {
            result.error("NOT_FOUND", "Exported file not found", null)
            return
        }
        val file = File(path)
        if (!file.exists()) {
            result.error("NOT_FOUND", "Exported file not found", null)
            return
        }

        try {
            val uri = getShareableUri(file)
            val resolvedMime = if (!mimeType.isNullOrBlank()) {
                mimeType
            } else {
                inferMimeType(file.name)
            }
            val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, resolvedMime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val chooser = Intent.createChooser(viewIntent, "Open exported file").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(chooser)
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.error("NO_APP", "No app found to open this file", null)
        } catch (e: Exception) {
            result.error("OPEN_FAILED", e.message ?: "Unable to open file", null)
        }
    }

    private fun handleShowInFolder(
        path: String?,
        folderPath: String?,
        result: MethodChannel.Result,
    ) {
        val targetPath = folderPath?.takeIf { it.isNotBlank() } ?: path
        if (targetPath.isNullOrBlank() || !File(targetPath).exists()) {
            result.error("NOT_FOUND", "Export folder not found", null)
            return
        }

        try {
            val rootsUri = DocumentsContract.buildRootsUri(
                "com.android.externalstorage.documents",
            )
            val folderIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(rootsUri, "vnd.android.document/root")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(folderIntent)
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            try {
                val fallbackIntent = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallbackIntent)
                result.success(true)
            } catch (_: ActivityNotFoundException) {
                result.error(
                    "NO_FILE_MANAGER",
                    "No file manager app available on this device",
                    null,
                )
            } catch (e: Exception) {
                result.error("OPEN_FOLDER_FAILED", e.message ?: "Unable to open folder", null)
            }
        } catch (e: Exception) {
            result.error("OPEN_FOLDER_FAILED", e.message ?: "Unable to open folder", null)
        }
    }

    private fun getShareableUri(file: File): Uri {
        val authority = "$packageName.fileprovider"
        return try {
            FileProvider.getUriForFile(this, authority, file)
        } catch (_: IllegalArgumentException) {
            val sharedDir = File(cacheDir, "shared_exports")
            if (!sharedDir.exists()) {
                sharedDir.mkdirs()
            }
            val copiedFile = File(sharedDir, file.name)
            file.copyTo(copiedFile, overwrite = true)
            FileProvider.getUriForFile(this, authority, copiedFile)
        }
    }

    private fun inferMimeType(fileName: String): String {
        val lower = fileName.lowercase()
        return when {
            lower.endsWith(".json") -> "application/json"
            lower.endsWith(".csv") -> "text/csv"
            lower.endsWith(".md") || lower.endsWith(".markdown") -> "text/markdown"
            else -> "*/*"
        }
    }
}
