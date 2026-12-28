package ng.olawande.sabiplay

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ComponentName
import android.content.ContentUris
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private var widgetChannel: MethodChannel? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingWrite: Pair<Uri, ByteArray>? = null
    private var pendingWriteResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(
                this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra("sabi_action")?.let { action ->
            widgetChannel?.invokeMethod("widgetAction", action)
        }
    }

    private fun audioPermission(): String =
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 2001) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermission?.success(granted)
            pendingPermission = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 2002) {
            val pending = pendingWrite
            val result = pendingWriteResult
            pendingWrite = null
            pendingWriteResult = null
            if (resultCode == Activity.RESULT_OK && pending != null) {
                Thread {
                    val ok = try {
                        contentResolver.openOutputStream(pending.first, "wt")?.use {
                            it.write(pending.second)
                        }
                        true
                    } catch (e: Exception) { false }
                    runOnUiThread { result?.success(ok) }
                }.start()
            } else {
                result?.success(false)
            }
        }
    }

    private fun queryAudio(): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        val collection = if (Build.VERSION.SDK_INT >= 29)
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        else MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DATA
        )
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0"
        contentResolver.query(
            collection, projection, selection, null,
            "${MediaStore.Audio.Media.TITLE} ASC"
        )?.use { c ->
            val idI = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            while (c.moveToNext()) {
                fun s(name: String): String? {
                    val i = c.getColumnIndex(name)
                    return if (i >= 0 && !c.isNull(i)) c.getString(i) else null
                }
                fun l(name: String): Long {
                    val i = c.getColumnIndex(name)
                    return if (i >= 0 && !c.isNull(i)) c.getLong(i) else 0L
                }
                val id = c.getLong(idI)
                val uri = ContentUris.withAppendedId(collection, id)
                val rawTrack = l(MediaStore.Audio.Media.TRACK).toInt()
                out.add(mapOf(
                    "uri" to uri.toString(),
                    "title" to (s(MediaStore.Audio.Media.TITLE) ?: "Unknown"),
                    "artist" to (s(MediaStore.Audio.Media.ARTIST) ?: "Unknown artist"),
                    "album" to (s(MediaStore.Audio.Media.ALBUM) ?: "Unknown album"),
                    "albumId" to l(MediaStore.Audio.Media.ALBUM_ID).toInt(),
                    "duration" to l(MediaStore.Audio.Media.DURATION).toInt(),
                    "dateAdded" to l(MediaStore.Audio.Media.DATE_ADDED).toInt(),
                    "size" to l(MediaStore.Audio.Media.SIZE).toInt(),
                    "year" to l(MediaStore.Audio.Media.YEAR).toInt(),
                    "track" to if (rawTrack > 1000) rawTrack % 1000 else rawTrack,
                    "mime" to (s(MediaStore.Audio.Media.MIME_TYPE) ?: ""),
                    "path" to (s(MediaStore.Audio.Media.DATA) ?: ""),
                    "genre" to ""
                ))
            }
        }
        return out
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        widgetChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "ng.olawande.sabiplay/widgets"
        )
        widgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidgets" -> {
                    NowPlayingWidget.refreshAll(this)
                    result.success(true)
                }
                "initialAction" -> result.success(intent?.getStringExtra("sabi_action"))
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ng.olawande.sabiplay/icon")
            .setMethodCallHandler { call, result ->
                if (call.method == "setIcon") {
                    val variant = call.argument<String>("variant") ?: "default"
                    val variants = listOf("default", "coral", "teal", "gold", "violet", "light")
                    val pm = packageManager
                    for (v in variants) {
                        pm.setComponentEnabledSetting(
                            ComponentName(packageName, "$packageName.Icon" + v.replaceFirstChar { it.uppercase() }),
                            if (v == variant) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            PackageManager.DONT_KILL_APP
                        )
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ng.olawande.sabiplay/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isWifiConnected" -> {
                        val cm = getSystemService(ConnectivityManager::class.java)
                        val caps = cm?.getNetworkCapabilities(cm.activeNetwork)
                        result.success(
                            caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true ||
                            caps?.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) == true)
                    }
                    "requestAudioPermission" -> {
                        val perm = audioPermission()
                        if (ContextCompat.checkSelfPermission(this, perm)
                            == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else {
                            pendingPermission = result
                            ActivityCompat.requestPermissions(this, arrayOf(perm), 2001)
                        }
                    }
                    "queryAudio" -> Thread {
                        try {
                            val rows = queryAudio()
                            runOnUiThread { result.success(rows) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("query", e.message, null) }
                        }
                    }.start()
                    "albumArt" -> Thread {
                        val albumId = (call.argument<Int>("albumId") ?: 0).toLong()
                        var bytes: ByteArray? = null
                        try {
                            if (Build.VERSION.SDK_INT >= 29) {
                                val uri = ContentUris.withAppendedId(
                                    MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI, albumId)
                                val bmp = contentResolver.loadThumbnail(uri, Size(512, 512), null)
                                val baos = java.io.ByteArrayOutputStream()
                                bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, baos)
                                bytes = baos.toByteArray()
                            } else {
                                val uri = Uri.parse(
                                    "content://media/external/audio/albumart/$albumId")
                                bytes = contentResolver.openInputStream(uri)?.readBytes()
                            }
                        } catch (e: Exception) { bytes = null }
                        runOnUiThread { result.success(bytes) }
                    }.start()
                    "readBytes" -> Thread {
                        val uri = Uri.parse(call.argument<String>("uri"))
                        val headOnly = call.argument<Boolean>("headOnly") ?: false
                        var bytes: ByteArray? = null
                        try {
                            contentResolver.openInputStream(uri)?.use { input ->
                                bytes = if (headOnly) {
                                    val buf = ByteArray(1024 * 1024)
                                    var total = 0
                                    while (total < buf.size) {
                                        val n = input.read(buf, total, buf.size - total)
                                        if (n <= 0) break
                                        total += n
                                    }
                                    buf.copyOf(total)
                                } else input.readBytes()
                            }
                        } catch (e: Exception) { bytes = null }
                        runOnUiThread { result.success(bytes) }
                    }.start()
                    "writeBytes" -> {
                        val uri = Uri.parse(call.argument<String>("uri"))
                        val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                        Thread {
                            try {
                                contentResolver.openOutputStream(uri, "wt")?.use {
                                    it.write(bytes)
                                }
                                // Refresh MediaStore metadata.
                                try {
                                    val path = uri.path
                                    if (path != null) {
                                        android.media.MediaScannerConnection.scanFile(
                                            this, arrayOf(File(path).absolutePath), null, null)
                                    }
                                } catch (e: Exception) {}
                                runOnUiThread { result.success(true) }
                            } catch (e: RecoverableSecurityException) {
                                pendingWrite = Pair(uri, bytes)
                                pendingWriteResult = result
                                try {
                                    startIntentSenderForResult(
                                        e.userAction.actionIntent.intentSender,
                                        2002, null, 0, 0, 0)
                                } catch (ex: IntentSender.SendIntentException) {
                                    runOnUiThread { result.success(false) }
                                }
                            } catch (e: SecurityException) {
                                if (Build.VERSION.SDK_INT >= 30) {
                                    pendingWrite = Pair(uri, bytes)
                                    pendingWriteResult = result
                                    try {
                                        val pi = MediaStore.createWriteRequest(
                                            contentResolver, listOf(uri))
                                        startIntentSenderForResult(
                                            pi.intentSender, 2002, null, 0, 0, 0)
                                    } catch (ex: Exception) {
                                        runOnUiThread { result.success(false) }
                                    }
                                } else {
                                    runOnUiThread { result.success(false) }
                                }
                            } catch (e: Exception) {
                                runOnUiThread { result.success(false) }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
