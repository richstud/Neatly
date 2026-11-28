package com.growwww.neatly

import android.Manifest
import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.StorageStatsManager
import android.app.usage.UsageStatsManager
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.os.storage.StorageManager
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "neatly/native"
    private val executor = Executors.newFixedThreadPool(3)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var permissionResult: MethodChannel.Result? = null
    private var deleteResult: MethodChannel.Result? = null

    companion object {
        private const val REQ_MEDIA = 4101
        private const val REQ_DELETE = 4102
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                    "timezone" -> result.success(java.util.TimeZone.getDefault().id)
                    "storageInfo" -> {
                        val s = StatFs(Environment.getDataDirectory().path)
                        result.success(mapOf("total" to s.totalBytes, "free" to s.availableBytes))
                    }
                    "hasMediaPermission" -> result.success(hasMediaPermission())
                    "requestMediaPermission" -> requestMediaPermission(result)
                    "scanMedia" -> background(result) { scanMedia() }
                    "findDuplicates" -> background(result) { findDuplicates() }
                    "thumbnail" -> background(result) { thumbnail(call.argument<String>("uri")!!) }
                    "deleteMedia" -> deleteMedia(
                        call.argument<List<String>>("uris") ?: emptyList(),
                        call.argument<Boolean>("trash") ?: false,
                        result
                    )
                    "hasUsageAccess" -> result.success(hasUsageAccess())
                    "openUsageAccess" -> openSettings(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS), result)
                    "listApps" -> background(result) { listApps() }
                    "openAppInfo" -> openSettings(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:" + call.argument<String>("package"))
                        ), result
                    )
                    "uninstall" -> openSettings(
                        Intent(Intent.ACTION_DELETE, Uri.parse("package:" + call.argument<String>("package"))),
                        result
                    )
                    "openBatterySettings" -> openSettings(
                        Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS), result
                    )
                    "openStorageSettings" -> openSettings(
                        Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS), result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    // ---------------------------------------------------------------- helpers

    private fun background(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                mainHandler.post { result.error("ERR", e.message, null) }
            }
        }
    }

    private fun openSettings(intent: Intent, result: MethodChannel.Result) {
        try {
            startActivity(intent)
        } catch (e: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_SETTINGS))
            } catch (_: Exception) {
            }
        }
        result.success(null)
    }

    // ------------------------------------------------------------ permissions

    private fun mediaPermissions(): Array<String> = when {
        Build.VERSION.SDK_INT >= 33 -> arrayOf(
            Manifest.permission.READ_MEDIA_IMAGES,
            Manifest.permission.READ_MEDIA_VIDEO
        )
        Build.VERSION.SDK_INT >= 30 -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        else -> arrayOf(
            Manifest.permission.READ_EXTERNAL_STORAGE,
            Manifest.permission.WRITE_EXTERNAL_STORAGE
        )
    }

    private fun hasMediaPermission(): Boolean = mediaPermissions().all {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestMediaPermission(result: MethodChannel.Result) {
        if (hasMediaPermission()) {
            result.success(true)
            return
        }
        permissionResult = result
        requestPermissions(mediaPermissions(), REQ_MEDIA)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_MEDIA) {
            permissionResult?.success(hasMediaPermission())
            permissionResult = null
        }
    }

    private fun hasUsageAccess(): Boolean {
        val ops = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= 29) {
            ops.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS, android.os.Process.myUid(), packageName
            )
        } else {
            @Suppress("DEPRECATION")
            ops.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS, android.os.Process.myUid(), packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    // ------------------------------------------------------------------ media

    private fun queryMedia(selection: String, args: Array<String>): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val modern = Build.VERSION.SDK_INT >= 29
        val projection = if (modern) arrayOf(
            "_id", "_display_name", "_size", "date_added", "date_modified",
            "media_type", "mime_type", "bucket_display_name", "relative_path"
        ) else arrayOf(
            "_id", "_display_name", "_size", "date_added", "date_modified",
            "media_type", "mime_type", "_data"
        )
        val filesUri = MediaStore.Files.getContentUri("external")
        contentResolver.query(filesUri, projection, selection, args, "_size DESC")?.use { c ->
            val iId = c.getColumnIndexOrThrow("_id")
            val iName = c.getColumnIndexOrThrow("_display_name")
            val iSize = c.getColumnIndexOrThrow("_size")
            val iAdded = c.getColumnIndexOrThrow("date_added")
            val iMod = c.getColumnIndexOrThrow("date_modified")
            val iType = c.getColumnIndexOrThrow("media_type")
            val iMime = c.getColumnIndexOrThrow("mime_type")
            val iBucket = if (modern) c.getColumnIndexOrThrow("bucket_display_name") else -1
            val iPath = c.getColumnIndexOrThrow(if (modern) "relative_path" else "_data")
            while (c.moveToNext()) {
                val id = c.getLong(iId)
                val isVideo = c.getInt(iType) == MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO
                val base = if (isVideo) MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                var date = c.getLong(iAdded)
                if (date == 0L) date = c.getLong(iMod)
                val path = c.getString(iPath) ?: ""
                val bucket = if (iBucket >= 0) (c.getString(iBucket) ?: "")
                else (File(path).parentFile?.name ?: "")
                out.add(
                    mapOf(
                        "id" to id,
                        "uri" to ContentUris.withAppendedId(base, id).toString(),
                        "name" to (c.getString(iName) ?: ""),
                        "size" to c.getLong(iSize),
                        "date" to date * 1000L,
                        "type" to if (isVideo) "video" else "image",
                        "mime" to (c.getString(iMime) ?: ""),
                        "bucket" to bucket,
                        "path" to path
                    )
                )
            }
        }
        return out
    }

    private fun scanMedia(): List<Map<String, Any?>> = queryMedia(
        "media_type=? OR media_type=?",
        arrayOf(
            MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(),
            MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString()
        )
    )

    /** Same size + same content fingerprint = duplicate. */
    private fun findDuplicates(): List<List<Map<String, Any?>>> {
        val images = queryMedia(
            "media_type=? AND _size>?",
            arrayOf(MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(), "20480")
        )
        val result = ArrayList<List<Map<String, Any?>>>()
        val bySize = images.groupBy { it["size"] as Long }.filter { it.value.size > 1 }
        for ((_, group) in bySize) {
            val byHash = group.groupBy { fingerprint(it["uri"] as String) }
            for ((hash, same) in byHash) {
                if (hash != null && same.size > 1) result.add(same)
            }
        }
        return result
    }

    /** MD5 of the first 1 MB (files already have identical size). */
    private fun fingerprint(uri: String): String? = try {
        contentResolver.openInputStream(Uri.parse(uri))?.use { input ->
            val md = MessageDigest.getInstance("MD5")
            val buf = ByteArray(64 * 1024)
            var total = 0
            while (total < 1024 * 1024) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
                total += n
            }
            md.digest().joinToString("") { "%02x".format(it) }
        }
    } catch (e: Exception) {
        null
    }

    @Suppress("DEPRECATION")
    private fun thumbnail(uriString: String): ByteArray? {
        val uri = Uri.parse(uriString)
        val bmp: Bitmap? = try {
            if (Build.VERSION.SDK_INT >= 29) {
                contentResolver.loadThumbnail(uri, Size(256, 256), null)
            } else {
                val id = ContentUris.parseId(uri)
                if (uriString.contains("/video/")) {
                    MediaStore.Video.Thumbnails.getThumbnail(
                        contentResolver, id, MediaStore.Video.Thumbnails.MINI_KIND, null
                    )
                } else {
                    MediaStore.Images.Thumbnails.getThumbnail(
                        contentResolver, id, MediaStore.Images.Thumbnails.MINI_KIND, null
                    )
                }
            }
        } catch (e: Exception) {
            null
        }
        if (bmp == null) return null
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 80, out)
        return out.toByteArray()
    }

    /**
     * Android 11+: shows the system "Allow Neatly to move/delete N items?" dialog.
     * trash = true moves files to the 30-day recoverable Trash.
     */
    private fun deleteMedia(uriStrings: List<String>, trash: Boolean, result: MethodChannel.Result) {
        if (uriStrings.isEmpty()) {
            result.success(false)
            return
        }
        val uris = uriStrings.map { Uri.parse(it) }
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val pending = if (trash) MediaStore.createTrashRequest(contentResolver, uris, true)
                else MediaStore.createDeleteRequest(contentResolver, uris)
                deleteResult = result
                startIntentSenderForResult(pending.intentSender, REQ_DELETE, null, 0, 0, 0)
            } catch (e: Exception) {
                deleteResult = null
                result.error("ERR", e.message, null)
            }
        } else {
            background(result) {
                var removed = 0
                for (u in uris) {
                    try {
                        removed += contentResolver.delete(u, null, null)
                    } catch (_: Exception) {
                    }
                }
                removed > 0
            }
        }
    }

    @Deprecated("Uses the platform result API for MediaStore requests")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_DELETE) {
            deleteResult?.success(resultCode == Activity.RESULT_OK)
            deleteResult = null
        }
    }

    // ------------------------------------------------------------------- apps

    private fun listApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val packages = pm.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.packageName }
            .distinct()
            .filter { it != packageName }

        val storage = getSystemService(Context.STORAGE_STATS_SERVICE) as StorageStatsManager
        val usage = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val usageStats = try {
            usage.queryAndAggregateUsageStats(now - 365L * 24 * 3600 * 1000, now)
        } catch (e: Exception) {
            emptyMap()
        }
        val user = android.os.Process.myUserHandle()

        return packages.mapNotNull { pkg ->
            try {
                @Suppress("DEPRECATION")
                val info = pm.getApplicationInfo(pkg, 0)
                val isSystem = (info.flags and ApplicationInfo.FLAG_SYSTEM) != 0 &&
                        (info.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0
                val stats = storage.queryStatsForPackage(StorageManager.UUID_DEFAULT, pkg, user)
                mapOf(
                    "package" to pkg,
                    "name" to pm.getApplicationLabel(info).toString(),
                    "appBytes" to stats.appBytes,
                    "dataBytes" to stats.dataBytes,
                    "cacheBytes" to stats.cacheBytes,
                    "lastUsed" to (usageStats[pkg]?.lastTimeUsed ?: 0L),
                    "system" to isSystem
                )
            } catch (e: Exception) {
                null
            }
        }
    }
}
