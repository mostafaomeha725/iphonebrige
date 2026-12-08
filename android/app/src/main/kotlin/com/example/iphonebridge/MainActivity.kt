package com.example.iphonebridge

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import android.telephony.PhoneStateListener
import android.telephony.TelephonyManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.NetworkInterface
import java.security.MessageDigest
import java.util.UUID

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL = "com.example.iphonebridge/native"
        private const val SMS_EVENT_CHANNEL = "com.example.iphonebridge/sms_events"
        private const val CALL_EVENT_CHANNEL = "com.example.iphonebridge/call_events"
        private const val ALERT_CHANNEL_ID = "phone_bridge_alerts"
    }

    private var smsSink: EventChannel.EventSink? = null
    private var smsReceiver: BroadcastReceiver? = null

    private var callSink: EventChannel.EventSink? = null
    private var telephonyManager: TelephonyManager? = null
    private var phoneStateListener: PhoneStateListener? = null
    private var lastCallState: Int = TelephonyManager.CALL_STATE_IDLE
    private var lastIncomingNumber: String = "Private / Restricted"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createAlertNotificationChannel()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLocalIpAddresses" -> result.success(getLocalIpAddresses())
                    "getBatteryLevel" -> result.success(getBatteryLevel())
                    "getDeviceName" -> result.success("${Build.MANUFACTURER} ${Build.MODEL}")
                    "startForegroundService" -> {
                        val status = call.argument<String>("statusText") ?: "Local bridge active"
                        val intent = Intent(this, BridgeForegroundService::class.java).apply {
                            putExtra(BridgeForegroundService.EXTRA_STATUS, status)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    }
                    "stopForegroundService" -> {
                        stopService(Intent(this, BridgeForegroundService::class.java))
                        result.success(true)
                    }
                    "requestBatteryOptimizationExemption" -> {
                        requestBatteryOptimizationExemption()
                        result.success(true)
                    }
                    "fetchSmsHistory" -> {
                        val limit = call.argument<Int>("limit") ?: 50
                        result.success(fetchSmsHistory(limit))
                    }
                    "showLocalNotification" -> {
                        val title = call.argument<String>("title") ?: "Phone Bridge"
                        val body = call.argument<String>("body") ?: ""
                        showLocalNotification(title, body)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, SMS_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    smsSink = events
                    registerSmsReceiver()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterSmsReceiver()
                    smsSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CALL_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    callSink = events
                    registerCallListener()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterCallListener()
                    callSink = null
                }
            })
    }

    private fun getLocalIpAddresses(): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        try {
            val interfaces = NetworkInterface.getNetworkInterfaces()
            while (interfaces != null && interfaces.hasMoreElements()) {
                val iface = interfaces.nextElement()
                if (!iface.isUp || iface.isLoopback) continue
                val addrs = iface.inetAddresses
                while (addrs.hasMoreElements()) {
                    val addr = addrs.nextElement()
                    if (addr is Inet4Address && !addr.isLoopbackAddress) {
                        val ip = addr.hostAddress ?: continue
                        val name = iface.name ?: "unknown"
                        val lower = name.lowercase()
                        val isHotspot = lower.contains("ap") ||
                            lower.contains("swlan") ||
                            lower.contains("wlan") ||
                            lower.contains("softap")
                        list.add(
                            mapOf(
                                "name" to name,
                                "ip" to ip,
                                "isHotspot" to isHotspot
                            )
                        )
                    }
                }
            }
        } catch (_: Exception) {
        }
        return list
    }

    private fun getBatteryLevel(): Int? {
        return try {
            val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
            bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        } catch (_: Exception) {
            null
        }
    }

    private fun requestBatteryOptimizationExemption() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
            }
        }
    }

    private fun fetchSmsHistory(limit: Int): List<Map<String, Any?>> {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return emptyList()
        }

        val items = mutableListOf<Map<String, Any?>>()
        val projection = arrayOf("_id", "address", "body", "date")
        try {
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                projection,
                null,
                null,
                "date DESC"
            )?.use { cursor ->
                val addrIdx = cursor.getColumnIndex("address")
                val bodyIdx = cursor.getColumnIndex("body")
                val dateIdx = cursor.getColumnIndex("date")
                var count = 0
                while (cursor.moveToNext() && count < limit) {
                    val addr = if (addrIdx >= 0) cursor.getString(addrIdx) ?: "Unknown" else "Unknown"
                    val body = if (bodyIdx >= 0) cursor.getString(bodyIdx) ?: "" else ""
                    val dateMs = if (dateIdx >= 0) cursor.getLong(dateIdx) else System.currentTimeMillis()
                    items.add(
                        mapOf(
                            "id" to deterministicId(addr, dateMs, body),
                            "senderAddress" to addr,
                            "body" to body,
                            "timestampMs" to dateMs,
                            "isMock" to false
                        )
                    )
                    count++
                }
            }
        } catch (_: Exception) {
        }
        return items
    }

    private fun registerSmsReceiver() {
        if (smsReceiver != null) return
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECEIVE_SMS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        smsReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
                val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
                if (messages.isNullOrEmpty()) return

                val grouped = mutableMapOf<String, StringBuilder>()
                var timestamp = System.currentTimeMillis()
                for (sms in messages) {
                    val sender = sms.displayOriginatingAddress ?: "Unknown"
                    timestamp = sms.timestampMillis
                    grouped.getOrPut(sender) { StringBuilder() }.append(sms.messageBody ?: "")
                }

                for ((sender, bodyBuilder) in grouped) {
                    val body = bodyBuilder.toString()
                    smsSink?.success(
                        mapOf(
                            "id" to deterministicId(sender, timestamp, body),
                            "senderAddress" to sender,
                            "body" to body,
                            "timestampMs" to timestamp,
                            "isMock" to false
                        )
                    )
                }
            }
        }
        val filter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(smsReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(smsReceiver, filter)
        }
    }

    private fun unregisterSmsReceiver() {
        smsReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        smsReceiver = null
    }

    @Suppress("DEPRECATION")
    private fun registerCallListener() {
        if (phoneStateListener != null) return
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_PHONE_STATE)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        telephonyManager = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        phoneStateListener = object : PhoneStateListener() {
            @Deprecated("Deprecated in Java")
            override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                if (!phoneNumber.isNullOrBlank()) {
                    lastIncomingNumber = phoneNumber
                }
                val mappedState = when (state) {
                    TelephonyManager.CALL_STATE_RINGING -> "ringing"
                    TelephonyManager.CALL_STATE_OFFHOOK -> "offhook"
                    TelephonyManager.CALL_STATE_IDLE -> {
                        if (lastCallState == TelephonyManager.CALL_STATE_RINGING) "missed" else "idle"
                    }
                    else -> null
                }

                if (mappedState != null && state != lastCallState) {
                    callSink?.success(
                        mapOf(
                            "id" to UUID.randomUUID().toString(),
                            "callerNumber" to lastIncomingNumber,
                            "state" to mappedState,
                            "timestampMs" to System.currentTimeMillis(),
                            "isMock" to false
                        )
                    )
                }
                lastCallState = state
                if (state == TelephonyManager.CALL_STATE_IDLE) {
                    lastIncomingNumber = "Private / Restricted"
                }
            }
        }
        telephonyManager?.listen(phoneStateListener, PhoneStateListener.LISTEN_CALL_STATE)
    }

    @Suppress("DEPRECATION")
    private fun unregisterCallListener() {
        phoneStateListener?.let {
            telephonyManager?.listen(it, PhoneStateListener.LISTEN_NONE)
        }
        phoneStateListener = null
    }

    private fun showLocalNotification(title: String, body: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        manager.notify((System.currentTimeMillis() % Int.MAX_VALUE).toInt(), notification)
    }

    private fun createAlertNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                ALERT_CHANNEL_ID,
                "Phone Bridge Alerts",
                NotificationManager.IMPORTANCE_HIGH
            )
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun deterministicId(sender: String, timestampMs: Long, body: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest("$sender|$timestampMs|$body".toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }.substring(0, 24)
    }

    override fun onDestroy() {
        unregisterSmsReceiver()
        unregisterCallListener()
        super.onDestroy()
    }
}
