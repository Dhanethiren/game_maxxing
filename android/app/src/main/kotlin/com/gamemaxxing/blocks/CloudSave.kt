package com.gamemaxxing.blocks

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Bundle
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailabilityLight
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.SnapshotsClient
import com.google.android.gms.games.SnapshotsClient.DataOrConflict
import com.google.android.gms.games.SnapshotsClient.SnapshotConflict
import com.google.android.gms.games.snapshot.Snapshot
import com.google.android.gms.games.snapshot.SnapshotMetadataChange
import com.google.android.gms.tasks.Task
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

/**
 * The player's progress in Google Play Games (Saved Games). This class only
 * carries it in and out: what is saved, and how two phones are brought
 * together, is decided in lib/services/cloud_save.dart.
 */
class CloudSave(private val activity: Activity, messenger: BinaryMessenger) {
    private var opened: Snapshot? = null
    private var conflict: SnapshotConflict? = null

    init {
        MethodChannel(messenger, "blox/cloud").setMethodCallHandler { call, result ->
            // Whatever Google Play services do, the game gets an answer.
            try {
                handle(call, result)
            } catch (e: Throwable) {
                result.error("cloud", "$e", null)
            }
        }
    }

    private val signIn get() = PlayGames.getGamesSignInClient(activity)
    private val saves get() = PlayGames.getSnapshotsClient(activity)

    private fun handle(call: MethodCall, result: MethodChannel.Result) = when (call.method) {
        "start" -> start(result)
        "connect" -> signIn.signIn().then(result) { it.isAuthenticated }
        "player" -> PlayGames.getPlayersClient(activity).currentPlayerId.then(result) { it }
        "open" -> {
            discard()
            saves.open(NAME, true, SnapshotsClient.RESOLUTION_POLICY_MANUAL).then(result, ::keep)
        }
        "save" -> save(call, result)
        "close" -> {
            discard()
            result.success(null)
        }
        else -> result.notImplemented()
    }

    /**
     * Called once the player has accepted the terms. Answers with this
     * installation's mark and whether the player is signed in, or with null if
     * the game has no Play Games ID yet (docs/LAUNCH_STEPS.md) or this is a
     * phone without Google.
     */
    private fun start(result: MethodChannel.Result) {
        val google = GoogleApiAvailabilityLight.getInstance().isGooglePlayServicesAvailable(activity)
        val withoutGoogle = google == ConnectionResult.SERVICE_MISSING || google == ConnectionResult.SERVICE_INVALID
        if (!isSetUp(activity) || withoutGoogle) return result.success(null)
        val file = mark(activity)
        if (!file.exists()) file.writeText(UUID.randomUUID().toString())
        val answer = {
            signIn.isAuthenticated.addOnCompleteListener {
                // An error is no more than a "not yet": the player can connect by hand.
                val connected = it.isSuccessful && it.result.isAuthenticated
                result.success(mapOf("mark" to file.readText(), "connected" to connected))
            }
        }
        if (begun) {
            answer()
            return
        }
        // The very first time. Google signs players in when a screen opens, and
        // the game's own has long been open: this one opens and closes unseen.
        begin(activity.application)
        CloudDoor.opened = {
            try {
                answer()
            } catch (e: Throwable) {
                result.error("cloud", "$e", null)
            }
        }
        val door = Intent(activity, CloudDoor::class.java)
        activity.startActivity(door.addFlags(Intent.FLAG_ACTIVITY_NO_ANIMATION))
    }

    /** Closes what is still open, for example after an error, without saving. */
    private fun discard() {
        opened?.let(saves::discardAndClose)
        opened = null
        conflict = null
    }

    /** Remembers what was opened, for [save]. Two versions = two phones saved at once. */
    private fun keep(found: DataOrConflict<Snapshot>): List<ByteArray> {
        conflict = if (found.isConflict) found.conflict else null
        opened = if (found.isConflict) null else found.data
        return listOfNotNull(opened, conflict?.snapshot, conflict?.conflictingSnapshot)
            .map { it.snapshotContents.readFully() }
    }

    /** Null when it is saved. After a conflict: what is there now, to look at once more. */
    private fun save(call: MethodCall, result: MethodChannel.Result) {
        val data = call.argument<ByteArray>("data")!!
        val about = SnapshotMetadataChange.Builder()
            .setDescription(call.argument<String>("about")!!)
            .setPlayedTimeMillis(call.argument<Number>("played")!!.toLong())
            .setCoverImage(BitmapFactory.decodeResource(activity.resources, R.drawable.cloud_cover))
            .build()
        val two = conflict
        if (two != null) {
            val contents = two.resolutionSnapshotContents
            check(contents.writeBytes(data)) { "not written" }
            val id = two.snapshot.metadata.snapshotId
            saves.resolveConflict(two.conflictId, id, about, contents).then(result, ::keep)
        } else {
            val one = checkNotNull(opened) { "nothing is open" }
            check(one.snapshotContents.writeBytes(data)) { "not written" }
            opened = null
            saves.commitAndClose(one, about).then(result) { null }
        }
    }

    private fun <T> Task<T>.then(result: MethodChannel.Result, answer: (T) -> Any?) {
        addOnCompleteListener {
            try {
                if (it.isSuccessful) result.success(answer(it.result))
                else result.error("cloud", "${it.exception}", null)
            } catch (e: Throwable) {
                result.error("cloud", "$e", null)
            }
        }
    }

    companion object {
        private const val NAME = "progress"
        private var begun = false

        /** False until android/app/src/main/res/values/games-ids.xml is there. */
        private fun isSetUp(context: Context) = context.getString(R.string.app_id) != "0"

        /**
         * Marks this installation, and that the player has accepted the terms
         * here. A backup never carries it to another phone, so two phones can't
         * take themselves for the same one.
         */
        private fun mark(context: Context) = File(context.noBackupFilesDir, "cloud")

        private fun begin(app: Application) {
            begun = true
            PlayGamesSdk.initialize(app)
        }

        /** At every later start: before the first screen opens, as Google advises. */
        fun onAppStart(app: Application) {
            if (isSetUp(app) && mark(app).exists()) begin(app)
        }
    }
}

/** Opens and closes at once, see [CloudSave.start]. */
class CloudDoor : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        finish()
        opened?.invoke()
        opened = null
    }

    companion object {
        var opened: (() -> Unit)? = null
    }
}
