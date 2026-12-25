package com.bbb_genclik_kulubu_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener2
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailabilityLight
import com.google.android.gms.fitness.FitnessLocal
import com.google.android.gms.fitness.LocalRecordingClient
import com.google.android.gms.fitness.data.LocalDataType
import com.google.android.gms.fitness.data.LocalField
import com.google.android.gms.fitness.request.LocalDataReadRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit

/**
 * Telefonun adım geçmişi (Dart: PhoneStepHistory.channel). Google Play hizmetlerinin Recording API'si telefonun adım
 * sayarını uygulama kapalıyken de kaydeder ve 10 gün saklar; Google hesabı gerekmez, veri telefonda kalır. Health
 * Connect'e adım gelmeyen telefonlarda (Android 9–13'te çoğu Xiaomi, Oppo, Vivo…) günün tamamı buradan okunur.
 *
 * `status`: -1 kullanılamaz (adım sensörü yok ya da Play hizmetleri yok / eski: ör. Google'sız Huawei), 2 Fiziksel
 * etkinlik izni yok, 3 hazır. `subscribe`: kaydı başlatır (izin verildiyse; tekrar çağrılabilir, kayıt bundan sonrasını tutar).
 * `counter`: adım sayarının (TYPE_STEP_COUNTER) şu anki değeri; Play hizmetleri gerekmez, okunamazsa null.
 * `steps`: aralığın toplamı (`from`/`to` ms; süresine göre olamayacak kayıt sayılmaz: [maxSteps]), okunamazsa null.
 */
object StepHistory {
    private const val CHANNEL = "genclik/step_history"
    private const val UNAVAILABLE = -1
    private const val DENIED = 2
    private const val READY = 3
    private const val COUNTER_WAIT_MS = 1500L

    /** Saatte en çok bu kadar adım ve okuma kayması payı (Dart: maxStepsPerHour, stepSlack; ikisi aynı kalmalı). */
    private const val MAX_STEPS_PER_HOUR = 20_000L
    private const val STEP_SLACK = 200L

    /**
     * [millis] sürede atılabilecek en çok adım: süreyle orantılı + pay. Üstü sayarın hatalı kaydıdır (ör. telefonun
     * aylardır biriken toplamı ya da birden 20 bin tek kayıtta: Xiaomi'de günde 500 bin göründü): o kayıt sayılmaz,
     * günün geri kalanı kalır.
     */
    private fun maxSteps(millis: Long): Long = STEP_SLACK + maxOf(0L, millis) * MAX_STEPS_PER_HOUR / 3_600_000L

    fun register(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(status(app))
                "subscribe" -> subscribe(app, result)
                "counter" -> counter(app, result)
                "steps" -> steps(app, call.argument<Number>("from")?.toLong(), call.argument<Number>("to")?.toLong(), result)
                else -> result.notImplemented()
            }
        }
    }

    private fun status(context: Context): Int {
        // Adım sensörü olmayan telefonda kayıt boş kalır: ekran 0'da beklemesin, "kullanılamıyor" desin.
        val sensors = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        if (sensors?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) == null) return UNAVAILABLE
        val gms = try {
            GoogleApiAvailabilityLight.getInstance()
                .isGooglePlayServicesAvailable(context, LocalRecordingClient.LOCAL_RECORDING_CLIENT_MIN_VERSION_CODE)
        } catch (e: Exception) {
            ConnectionResult.SERVICE_MISSING
        }
        if (gms != ConnectionResult.SUCCESS) return UNAVAILABLE
        return if (granted(context)) READY else DENIED
    }

    // Android 9 ve öncesinde bu izin yok (kurulumda verilir).
    private fun granted(context: Context): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
        context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    /**
     * Yeni bir dinleyiciyle bir kez okur. Bazı telefonlar önce bekletilen eski değeri, sonra güncelini verir: `flush`
     * bekleyenleri getirtir, bitince en son gelen değer döner. [COUNTER_WAIT_MS] içinde bitmezse eldeki değer (yoksa null).
     */
    private fun counter(context: Context, result: MethodChannel.Result) {
        val sensors = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val sensor = sensors?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (sensor == null || !granted(context)) {
            result.success(null)
            return
        }
        val handler = Handler(Looper.getMainLooper())
        var latest: Long? = null
        var done = false
        lateinit var listener: SensorEventListener2
        fun finish() {
            if (done) return
            done = true
            handler.removeCallbacksAndMessages(null)
            sensors.unregisterListener(listener)
            result.success(latest)
        }
        listener = object : SensorEventListener2 {
            override fun onSensorChanged(event: SensorEvent) {
                latest = event.values[0].toLong()
            }

            // Değer henüz gelmediyse beklenir (süre dolunca biter).
            override fun onFlushCompleted(sensor: Sensor) {
                if (latest != null) finish()
            }

            override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}
        }
        try {
            if (!sensors.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL, 0, handler)) {
                finish()
                return
            }
            sensors.flush(listener)
            handler.postDelayed({ finish() }, COUNTER_WAIT_MS)
        } catch (e: Exception) {
            finish()
        }
    }

    private fun subscribe(context: Context, result: MethodChannel.Result) {
        if (status(context) != READY) {
            result.success(false)
            return
        }
        try {
            FitnessLocal.getLocalRecordingClient(context)
                .subscribe(LocalDataType.TYPE_STEP_COUNT_DELTA)
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { result.success(false) }
        } catch (e: Exception) {
            result.success(false)
        }
    }

    private fun steps(context: Context, from: Long?, to: Long?, result: MethodChannel.Result) {
        if (from == null || to == null || to <= from || status(context) != READY) {
            result.success(null)
            return
        }
        try {
            val client = FitnessLocal.getLocalRecordingClient(context)
            // Kayıtlar tek tek: her kaydın süresi bilinir, süresine göre olamayacak kadar çok adımlı kayıt sayılmaz.
            val request = LocalDataReadRequest.Builder()
                .read(LocalDataType.TYPE_STEP_COUNT_DELTA)
                .setTimeRange(from, to, TimeUnit.MILLISECONDS)
                .build()
            client.readData(request)
                .addOnSuccessListener { response ->
                    var total = 0.0
                    var points = 0
                    for (set in response.dataSets) {
                        for (point in set.dataPoints) {
                            points++
                            val start = point.getStartTime(TimeUnit.MILLISECONDS)
                            val end = point.getEndTime(TimeUnit.MILLISECONDS)
                            val steps = point.getValue(LocalField.FIELD_STEPS).asInt().toLong()
                            if (steps < 0 || steps > maxSteps(end - start)) continue
                            total += share(steps, start, end, from, to)
                        }
                    }
                    // Kayıt gelmediyse (bu sürümde tek tek okuma desteklenmiyorsa da) toplu okuma.
                    if (points > 0) result.success(Math.round(total)) else hourly(client, from, to, result)
                }
                .addOnFailureListener { hourly(client, from, to, result) }
        } catch (e: Exception) {
            result.success(null)
        }
    }

    /** Kaydın aralığa düşen payı: gece yarısını aşan kayıt süresine göre bölünür. */
    private fun share(steps: Long, start: Long, end: Long, from: Long, to: Long): Double {
        if (end <= start) return if (start in from until to) steps.toDouble() else 0.0
        val overlap = minOf(end, to) - maxOf(start, from)
        return if (overlap <= 0) 0.0 else steps * overlap.toDouble() / (end - start)
    }

    /** Yedek: saatlik toplamlar; saatte atılabilecekten fazlası olan saat sayılmaz. */
    private fun hourly(client: LocalRecordingClient, from: Long, to: Long, result: MethodChannel.Result) {
        try {
            val request = LocalDataReadRequest.Builder()
                .aggregate(LocalDataType.TYPE_STEP_COUNT_DELTA)
                .bucketByTime(1, TimeUnit.HOURS)
                .setTimeRange(from, to, TimeUnit.MILLISECONDS)
                .build()
            client.readData(request)
                .addOnSuccessListener { response ->
                    var total = 0L
                    for (bucket in response.buckets) {
                        var hour = 0L
                        for (set in bucket.dataSets) {
                            for (point in set.dataPoints) hour += point.getValue(LocalField.FIELD_STEPS).asInt()
                        }
                        val span = bucket.getEndTime(TimeUnit.MILLISECONDS) - bucket.getStartTime(TimeUnit.MILLISECONDS)
                        if (hour >= 0 && hour <= maxSteps(span)) total += hour
                    }
                    result.success(total)
                }
                .addOnFailureListener { result.success(null) }
        } catch (e: Exception) {
            result.success(null)
        }
    }
}
