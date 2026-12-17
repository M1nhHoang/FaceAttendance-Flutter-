package ai.azvision.faceattendance

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityServiceException
import com.google.android.play.core.integrity.StandardIntegrityException
import com.google.android.play.core.integrity.StandardIntegrityManager
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenProvider
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import com.google.android.play.core.integrity.model.IntegrityErrorCode
import com.google.android.play.core.integrity.model.StandardIntegrityErrorCode
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Play Integrity standard requests for the Dart side (`attest_platform.dart`).
 *
 * Three calls:
 *  - `availability`: whether the Play Store and Play services are installed at
 *    all, so a device that can never attest is told apart from one that failed;
 *  - `prepare(cloudProjectNumber, force)`: warms up a token provider. It takes a
 *    few seconds, so the app calls it well before a check (when it starts, when
 *    the check screen or the kiosk opens) and keeps the provider for the life of
 *    the process. `force` drops the provider first, for the one error that says
 *    it went stale (INTEGRITY_TOKEN_PROVIDER_INVALID);
 *  - `request(requestHash)`: a token bound to the hash of the check's client
 *    data. A few hundred milliseconds once the provider is ready.
 *
 * Every failure is answered as the NAME of the error code
 * (`StandardIntegrityErrorCode`), which is what the server's failure log shows HR.
 * The names come from a `when` over the library's own constants rather than from
 * reflection, because the release build is minified and the constants are inlined.
 *
 * All callbacks of the Play tasks arrive on the main thread, which is the thread
 * a method channel's result must be answered on.
 */
class IntegrityChannel(context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val NAME = "ai.azvision.faceattendance/integrity"
    }

    private val appContext = context.applicationContext
    private val channel = MethodChannel(messenger, NAME)

    /** Created on first use: building it touches Play services. */
    private val manager: StandardIntegrityManager by lazy {
        IntegrityManagerFactory.createStandard(appContext)
    }

    private var provider: StandardIntegrityTokenProvider? = null
    private var providerProject: Long? = null

    /** Callers waiting on the prepare in flight, so two never run at once. */
    private var waiting: MutableList<MethodChannel.Result>? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "availability" -> result.success(
                mapOf(
                    "playStore" to isInstalled("com.android.vending"),
                    "playServices" to isInstalled("com.google.android.gms"),
                )
            )
            "prepare" -> {
                val project = call.argument<Number>("cloudProjectNumber")?.toLong()
                if (project == null) {
                    result.error("CLOUD_PROJECT_NUMBER_IS_INVALID", "no project number", null)
                    return
                }
                prepare(project, call.argument<Boolean>("force") ?: false, result)
            }
            "request" -> {
                val hash = call.argument<String>("requestHash")
                if (hash.isNullOrEmpty()) {
                    result.error("INVALID_REQUEST_HASH", "no request hash", null)
                    return
                }
                request(hash, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun prepare(project: Long, force: Boolean, result: MethodChannel.Result) {
        if (force || providerProject != project) {
            provider = null
        }
        if (provider != null) {
            result.success(null)
            return
        }
        waiting?.let {
            it.add(result)
            return
        }
        val queue = mutableListOf(result)
        waiting = queue
        try {
            manager.prepareIntegrityToken(
                PrepareIntegrityTokenRequest.builder()
                    .setCloudProjectNumber(project)
                    .build()
            )
                .addOnSuccessListener { tokenProvider ->
                    provider = tokenProvider
                    providerProject = project
                    waiting = null
                    queue.forEach { it.success(null) }
                }
                .addOnFailureListener { error ->
                    waiting = null
                    val code = codeOf(error)
                    queue.forEach { it.error(code, error.message, null) }
                }
        } catch (error: Exception) {
            waiting = null
            val code = codeOf(error)
            queue.forEach { it.error(code, error.message, null) }
        }
    }

    private fun request(hash: String, result: MethodChannel.Result) {
        val current = provider
        if (current == null) {
            // The Dart side prepares first; this only happens when the process
            // lost the provider in between. It prepares again and retries.
            result.error("INTEGRITY_TOKEN_PROVIDER_INVALID", "not prepared", null)
            return
        }
        try {
            current.request(
                StandardIntegrityTokenRequest.builder()
                    .setRequestHash(hash)
                    .build()
            )
                .addOnSuccessListener { token -> result.success(token.token()) }
                .addOnFailureListener { error ->
                    val code = codeOf(error)
                    if (code == "INTEGRITY_TOKEN_PROVIDER_INVALID") provider = null
                    result.error(code, error.message, null)
                }
        } catch (error: Exception) {
            result.error(codeOf(error), error.message, null)
        }
    }

    private fun isInstalled(packageName: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            appContext.packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            appContext.packageManager.getPackageInfo(packageName, 0)
        }
        true
    } catch (missing: PackageManager.NameNotFoundException) {
        false
    }

    private fun codeOf(error: Throwable): String = when (error) {
        is StandardIntegrityException -> standardName(error.errorCode)
        is IntegrityServiceException -> classicName(error.errorCode)
        else -> error.javaClass.simpleName.ifEmpty { "INTERNAL_ERROR" }
    }

    private fun standardName(code: Int): String = when (code) {
        StandardIntegrityErrorCode.API_NOT_AVAILABLE -> "API_NOT_AVAILABLE"
        StandardIntegrityErrorCode.PLAY_STORE_NOT_FOUND -> "PLAY_STORE_NOT_FOUND"
        StandardIntegrityErrorCode.NETWORK_ERROR -> "NETWORK_ERROR"
        StandardIntegrityErrorCode.APP_NOT_INSTALLED -> "APP_NOT_INSTALLED"
        StandardIntegrityErrorCode.PLAY_SERVICES_NOT_FOUND -> "PLAY_SERVICES_NOT_FOUND"
        StandardIntegrityErrorCode.APP_UID_MISMATCH -> "APP_UID_MISMATCH"
        StandardIntegrityErrorCode.TOO_MANY_REQUESTS -> "TOO_MANY_REQUESTS"
        StandardIntegrityErrorCode.CANNOT_BIND_TO_SERVICE -> "CANNOT_BIND_TO_SERVICE"
        StandardIntegrityErrorCode.GOOGLE_SERVER_UNAVAILABLE -> "GOOGLE_SERVER_UNAVAILABLE"
        StandardIntegrityErrorCode.PLAY_STORE_VERSION_OUTDATED -> "PLAY_STORE_VERSION_OUTDATED"
        StandardIntegrityErrorCode.PLAY_SERVICES_VERSION_OUTDATED ->
            "PLAY_SERVICES_VERSION_OUTDATED"
        StandardIntegrityErrorCode.CLOUD_PROJECT_NUMBER_IS_INVALID ->
            "CLOUD_PROJECT_NUMBER_IS_INVALID"
        StandardIntegrityErrorCode.REQUEST_HASH_TOO_LONG -> "REQUEST_HASH_TOO_LONG"
        StandardIntegrityErrorCode.CLIENT_TRANSIENT_ERROR -> "CLIENT_TRANSIENT_ERROR"
        StandardIntegrityErrorCode.INTEGRITY_TOKEN_PROVIDER_INVALID ->
            "INTEGRITY_TOKEN_PROVIDER_INVALID"
        StandardIntegrityErrorCode.INTERNAL_ERROR -> "INTERNAL_ERROR"
        else -> "ERROR_$code"
    }

    /** The classic API's codes, should one ever arrive on this path. */
    private fun classicName(code: Int): String = when (code) {
        IntegrityErrorCode.API_NOT_AVAILABLE -> "API_NOT_AVAILABLE"
        IntegrityErrorCode.PLAY_STORE_NOT_FOUND -> "PLAY_STORE_NOT_FOUND"
        IntegrityErrorCode.NETWORK_ERROR -> "NETWORK_ERROR"
        IntegrityErrorCode.APP_NOT_INSTALLED -> "APP_NOT_INSTALLED"
        IntegrityErrorCode.PLAY_SERVICES_NOT_FOUND -> "PLAY_SERVICES_NOT_FOUND"
        IntegrityErrorCode.APP_UID_MISMATCH -> "APP_UID_MISMATCH"
        IntegrityErrorCode.TOO_MANY_REQUESTS -> "TOO_MANY_REQUESTS"
        IntegrityErrorCode.CANNOT_BIND_TO_SERVICE -> "CANNOT_BIND_TO_SERVICE"
        IntegrityErrorCode.GOOGLE_SERVER_UNAVAILABLE -> "GOOGLE_SERVER_UNAVAILABLE"
        IntegrityErrorCode.PLAY_STORE_VERSION_OUTDATED -> "PLAY_STORE_VERSION_OUTDATED"
        IntegrityErrorCode.PLAY_SERVICES_VERSION_OUTDATED -> "PLAY_SERVICES_VERSION_OUTDATED"
        IntegrityErrorCode.CLOUD_PROJECT_NUMBER_IS_INVALID -> "CLOUD_PROJECT_NUMBER_IS_INVALID"
        IntegrityErrorCode.CLIENT_TRANSIENT_ERROR -> "CLIENT_TRANSIENT_ERROR"
        IntegrityErrorCode.INTERNAL_ERROR -> "INTERNAL_ERROR"
        else -> "ERROR_$code"
    }
}
