package com.adilhanney.saber

import android.os.Bundle
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import com.adilhanney.saber.folder.FolderImportChannel
import com.adilhanney.saber.word.WordConverterChannel
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent.FLAG_ACTIVITY_NEW_TASK

class MainActivity: FlutterActivity() {
    private var stylusChannel: MethodChannel? = null
    private var reportAllKeys = false
    private val doubleTapFilter = DuplicateKeyFilter()
    private var wordConverterChannel: WordConverterChannel? = null
    private var mcpServiceChannel: McpServiceChannel? = null
    private var folderImportChannel: FolderImportChannel? = null
    private var refreshRate: RefreshRateController? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        stylusChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.adilhanney.saber/stylus_keys"
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "setTestMode") {
                    reportAllKeys = call.arguments == true
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
        val refreshRateController = RefreshRateController(window)
        refreshRate = refreshRateController
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.adilhanney.saber/screen_refresh"
        ).setMethodCallHandler { call, result ->
            if (call.method == "setSlowWhenIdle") {
                refreshRateController.slowWhenIdle = call.arguments == true
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        wordConverterChannel = WordConverterChannel(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger
        )
        mcpServiceChannel = McpServiceChannel(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger
        )
        folderImportChannel = FolderImportChannel(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        wordConverterChannel?.dispose()
        wordConverterChannel = null
        mcpServiceChannel?.dispose()
        mcpServiceChannel = null
        folderImportChannel?.dispose()
        folderImportChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        refreshRate?.onInput()
        if (reportAllKeys) {
            stylusChannel?.invokeMethod("keyEvent", mapOf(
                "keyCode" to event.keyCode,
                "action" to event.action,
                "source" to event.source
            ))
        }

        if (event.keyCode != STYLUS_DOUBLE_TAP_KEY_CODE) return super.dispatchKeyEvent(event)

        if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0
            && doubleTapFilter.accept(event.eventTime)) {
            stylusChannel?.invokeMethod("doubleTap", null)
        }
        return true
    }

    /** The pen hovering above the screen, or a mouse. */
    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean {
        refreshRate?.onInput()
        return super.dispatchGenericMotionEvent(event)
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        refreshRate?.onInput()
        // Stop batching stylus events until the next frame, so ink gets them sooner.
        if (event.actionMasked == MotionEvent.ACTION_DOWN &&
            event.isFromSource(InputDevice.SOURCE_STYLUS)
        ) {
            window.decorView.requestUnbufferedDispatch(event)
        }
        return super.dispatchTouchEvent(event)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        if (intent.getIntExtra("org.chromium.chrome.extra.TASK_ID", -1) == this.taskId) {
            this.finish()
            intent.addFlags(FLAG_ACTIVITY_NEW_TASK);
            startActivity(intent);
        }
        super.onCreate(savedInstanceState)

        WindowCompat.setDecorFitsSystemWindows(window, false)

        val windowInsetsController = WindowCompat.getInsetsController(window, window.decorView)
        windowInsetsController.isAppearanceLightNavigationBars = true
    }

    override fun onResume() {
        super.onResume()
        refreshRate?.onResume()
    }

    override fun onPause() {
        refreshRate?.onPause()
        super.onPause()
    }

    companion object {
        /** Reported for an M-Pencil double tap on Huawei MatePad. */
        private const val STYLUS_DOUBLE_TAP_KEY_CODE = 718
    }
}
