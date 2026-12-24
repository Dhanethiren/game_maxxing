package com.gamemaxxing.blocks

import android.app.Activity
import android.graphics.Rect
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import com.google.android.gms.tasks.Task
import com.google.android.play.agesignals.AgeSignalsAccessRequest
import com.google.android.play.agesignals.AgeSignalsManagerFactory
import com.google.android.play.agesignals.AgeSignalsRequest
import com.google.android.play.agesignals.ApplicableAgeFeaturesRequest
import com.google.android.play.agesignals.model.AgeSignalsStatus
import com.google.android.play.agesignals.model.ApplicableAgeFeature
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Answers the small questions in lib/services/phone.dart. */
class Phone(private val activity: Activity, messenger: BinaryMessenger) {
    private val store by lazy { AgeSignalsManagerFactory.create(activity) }

    init {
        MethodChannel(messenger, "blox/phone").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "othersPlay" -> result.success(othersPlay())
                    "keepEdges" -> {
                        keepEdges(call.argument<Int>("top")!!, call.argument<Int>("bottom")!!)
                        result.success(null)
                    }

                    // The player's age, only where the law makes every app ask.
                    "ageLaw" -> store
                        .getApplicableAgeFeatures(ApplicableAgeFeaturesRequest.builder().build())
                        .answer(result) { ApplicableAgeFeature.MANDATORY_SHARING in it.features() }
                    "ageShared" -> store
                        .requestAgeSignalsAccess(
                            AgeSignalsAccessRequest.builder().setActivity(activity).build(),
                        )
                        .answer(result) { it.ageSignalsStatus() == AgeSignalsStatus.SHARED }
                    "ageLower" -> store
                        .checkAgeSignals(AgeSignalsRequest.builder().build())
                        .answer(result) { it.ageLower() }

                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error(call.method, "$e", null)
            }
        }
    }

    private fun <T> Task<T>.answer(result: MethodChannel.Result, value: (T) -> Any?) {
        addOnCompleteListener {
            if (it.isSuccessful) result.success(value(it.result))
            else result.error("age", "${it.exception}", null)
        }
    }

    /**
     * The player is already listening to something (music, a podcast), or is on
     * the phone. The game's own sounds don't count: their usage is GAME
     * (lib/audio/sound_service.dart).
     */
    private fun othersPlay(): Boolean {
        val audio = activity.getSystemService(AudioManager::class.java)
        if (audio.mode != AudioManager.MODE_NORMAL) return true
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return audio.isMusicActive
        return audio.activePlaybackConfigurations.any {
            it.audioAttributes.usage == AudioAttributes.USAGE_MEDIA
        }
    }

    /** No "back" swipe from the sides between [top] and [bottom]: blocks are dragged there. */
    private fun keepEdges(top: Int, bottom: Int) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val window = activity.window.decorView
        window.systemGestureExclusionRects =
            if (bottom > top) listOf(Rect(0, top, window.width, bottom)) else emptyList()
    }
}
