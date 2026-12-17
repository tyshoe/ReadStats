package com.tyshoe.readstats

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.net.Uri
import android.provider.Telephony
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Hands share images to other apps. Its own class so its authority can't clash with a plugin's. */
class ShareImageProvider : FileProvider()

/**
 * Sends a share image straight to one app, or puts it on the clipboard.
 *
 * An app is offered only if it is installed and says it accepts a PNG, so a
 * button never leads nowhere. Every package here is also listed under
 * `<queries>` in the manifest; without that Android reports it as missing.
 *
 * The same channel exists on iOS (AppDelegate.swift), so the Dart side is
 * shared.
 */
class ShareTargetsChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    init {
        MethodChannel(messenger, "com.tyshoe.readstats/share_targets").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "available" -> result.success(TARGETS.filter { intentFor(it) != null })
                "send" -> result.success(
                    send(call.argument("target")!!, call.argument("path")!!, call.argument("text"))
                )
                "copy" -> {
                    val clip = ClipData.newUri(
                        activity.contentResolver, "ReadStats", uriFor(call.argument("path")!!)
                    )
                    val clipboard =
                        activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(clip)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("failed", e.message, null)
        }
    }

    private fun send(target: String, path: String, text: String?): Boolean {
        val intent = intentFor(target) ?: return false
        val uri = uriFor(path)
        intent.putExtra(Intent.EXTRA_STREAM, uri)
        if (text != null) intent.putExtra(Intent.EXTRA_TEXT, text)
        // The read grant travels with the clip data, through a chooser too.
        intent.clipData = ClipData.newRawUri(null, uri)
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // Some apps take images in several places (Facebook: feed, story,
        // group). The chooser then lists only that app's own.
        val several = handlers(intent) > 1
        activity.startActivity(if (several) Intent.createChooser(intent, null) else intent)
        return true
    }

    /** An image share aimed at [target], or null if nothing on the phone takes it. */
    private fun intentFor(target: String): Intent? {
        val intent = packagesFor(target)
            .map { Intent(Intent.ACTION_SEND).setType("image/png").setPackage(it) }
            .firstOrNull { handlers(it) > 0 } ?: return null
        if (!target.startsWith("instagram")) return intent
        val place = instagramPlace(target, intent)
        // Without its own way in, a message button would open something else.
        // Stories falls back to Instagram's own list of places.
        if (place == null) return if (target == "instagramMessage") null else intent
        return intent.setClassName(place.packageName, place.name)
    }

    /**
     * Where in Instagram [target] goes. Instagram lists its feed, Stories and
     * messages as separate activities that take an image, the same ones the
     * system share sheet shows. They are told apart by name at run time, since
     * the full names change between versions. (Its documented Stories intent
     * needs an app registered with Meta.)
     */
    @Suppress("DEPRECATION")
    private fun instagramPlace(target: String, intent: Intent): ActivityInfo? {
        val places = activity.packageManager.queryIntentActivities(intent, 0)
            .map { it.activityInfo }
            .filter { it.exported }
            .sortedBy { it.name.length }
        val word = if (target == "instagramStories") "story" else "direct"
        return places.firstOrNull { it.name.contains(word, ignoreCase = true) }
    }

    private fun packagesFor(target: String): List<String> = when (target) {
        "messages" -> listOfNotNull(Telephony.Sms.getDefaultSmsPackage(activity))
        "whatsapp" -> listOf("com.whatsapp", "com.whatsapp.w4b")
        "instagramStories", "instagramMessage" -> listOf("com.instagram.android")
        "messenger" -> listOf("com.facebook.orca")
        "facebook" -> listOf("com.facebook.katana")
        "snapchat" -> listOf("com.snapchat.android")
        "discord" -> listOf("com.discord")
        "threads" -> listOf("com.instagram.barcelona")
        "x" -> listOf("com.twitter.android")
        "linkedin" -> listOf("com.linkedin.android")
        else -> emptyList()
    }

    @Suppress("DEPRECATION")
    private fun handlers(intent: Intent): Int =
        activity.packageManager.queryIntentActivities(intent, 0).size

    private fun uriFor(path: String): Uri =
        FileProvider.getUriForFile(activity, "${activity.packageName}.share_images", File(path))

    private companion object {
        val TARGETS = listOf(
            "messages", "instagramMessage", "instagramStories", "facebook",
            "messenger", "whatsapp", "snapchat", "discord", "threads", "x",
            "linkedin",
        )
    }
}
