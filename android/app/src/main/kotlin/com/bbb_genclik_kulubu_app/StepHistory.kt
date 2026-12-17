package com.bbb_genclik_kulubu_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.os.Build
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
 * `steps`: aralığın toplamı (`from`/`to` ms), okunamazsa null.
 */
object StepHistory {
    private const val CHANNEL = "genclik/step_history"
    private const val UNAVAILABLE = -1
    private const val DENIED = 2
    private const val READY = 3

    fun register(context: Context, messenger: BinaryMessenger) {
        val app = context.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(status(app))
                "subscribe" -> subscribe(app, result)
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
        // Android 9 ve öncesinde bu izin yok (kurulumda verilir).
        val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED
        return if (granted) READY else DENIED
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
            val request = LocalDataReadRequest.Builder()
                .aggregate(LocalDataType.TYPE_STEP_COUNT_DELTA)
                .bucketByTime(1, TimeUnit.DAYS)
                .setTimeRange(from, to, TimeUnit.MILLISECONDS)
                .build()
            FitnessLocal.getLocalRecordingClient(context)
                .readData(request)
                .addOnSuccessListener { response ->
                    var total = 0L
                    for (bucket in response.buckets) {
                        for (set in bucket.dataSets) {
                            for (point in set.dataPoints) total += point.getValue(LocalField.FIELD_STEPS).asInt()
                        }
                    }
                    result.success(total)
                }
                .addOnFailureListener { result.success(null) }
        } catch (e: Exception) {
            result.success(null)
        }
    }
}
