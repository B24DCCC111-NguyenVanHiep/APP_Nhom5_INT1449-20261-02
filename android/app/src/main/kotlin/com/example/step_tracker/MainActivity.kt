package com.example.step_tracker

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    private val stepDetectorChannel = "com.example.step_tracker/step_detector"
    private val stepCounterChannel = "com.example.step_tracker/step_counter"

    private val mainHandler = Handler(Looper.getMainLooper())
    private val active = HashMap<String, Pair<SensorManager, SensorEventListener>>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // STEP_DETECTOR: mỗi bước chân phát ngay 1 sự kiện (+1).
        registerSensorChannel(messenger, stepDetectorChannel, Sensor.TYPE_STEP_DETECTOR) { 1 }

        // STEP_COUNTER: tổng bước cộng dồn của máy. Tự đăng ký với độ trễ báo cáo = 0
        // (thư viện pedometer dùng mặc định nên phần cứng có thể gộp lô, trễ rất lâu).
        registerSensorChannel(messenger, stepCounterChannel, Sensor.TYPE_STEP_COUNTER) { event ->
            event.values[0].toLong()
        }
    }

    private fun registerSensorChannel(
        messenger: io.flutter.plugin.common.BinaryMessenger,
        channelName: String,
        sensorType: Int,
        toValue: (SensorEvent) -> Any,
    ) {
        EventChannel(messenger, channelName).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                if (events == null) return
                unregister(channelName)
                val manager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                val sensor = manager?.getDefaultSensor(sensorType)
                if (manager == null || sensor == null) {
                    events.error("NO_SENSOR", "Thiết bị không có cảm biến bước chân", null)
                    return
                }
                val listener = object : SensorEventListener {
                    override fun onSensorChanged(event: SensorEvent) {
                        val value = toValue(event)
                        mainHandler.post { events.success(value) }
                    }

                    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                }
                // SENSOR_DELAY_FASTEST + maxReportLatency = 0 => không gộp lô, độ trễ thấp nhất.
                val ok = try {
                    manager.registerListener(
                        listener,
                        sensor,
                        SensorManager.SENSOR_DELAY_FASTEST,
                        0
                    )
                } catch (e: SecurityException) {
                    false
                }
                if (!ok) {
                    events.error("REGISTER_FAILED", "Không đăng ký được cảm biến", null)
                    return
                }
                active[channelName] = Pair(manager, listener)
            }

            override fun onCancel(arguments: Any?) {
                unregister(channelName)
            }
        })
    }

    private fun unregister(channelName: String) {
        active.remove(channelName)?.let { (manager, listener) ->
            manager.unregisterListener(listener)
        }
    }

    override fun onDestroy() {
        for (name in active.keys.toList()) unregister(name)
        super.onDestroy()
    }
}
