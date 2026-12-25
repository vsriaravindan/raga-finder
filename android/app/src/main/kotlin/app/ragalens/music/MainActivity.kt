package app.ragalens.music

import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Tiny log bridge used by integration_test/app_flows_test.dart to drop
        // screenshot markers into logcat in real time, so the CI watcher can
        // capture the emulator screen at each checkpoint. It only writes a log
        // line; it reads nothing and changes no app behaviour.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ragalens/e2e")
            .setMethodCallHandler { call, result ->
                if (call.method == "log") {
                    Log.i("RAGALENS", call.arguments as? String ?: "")
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
