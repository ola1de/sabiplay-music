package ng.olawande.sabiplay

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android 13+ needs runtime permission for the playback notification.
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(
                this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001
            )
        }
    }

    private var widgetChannel: MethodChannel? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra("sabi_action")?.let { action ->
            widgetChannel?.invokeMethod("widgetAction", action)
        }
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
    }
}
