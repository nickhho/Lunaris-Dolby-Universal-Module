/*
 * Copyright (C) 2023-24 Paranoid Android
 *           (C) 2024-2025 Lunaris AOSP
 * SPDX-License-Identifier: Apache-2.0
 *
 * Universal port (By Yudharn): the public API of this class is identical to the original,
 * but it no longer extends AudioEffect (its constructor and setParameter/getParameter(int, byte[])
 * are @hide). The AudioEffect is created and called via reflection after hidden-API exemptions
 * are opened with HiddenApiBypass, so the APK needs neither the platform key nor android.uid.system.
 */

package org.lunaris.dolby.audio

import android.media.audiofx.AudioEffect
import android.os.Build
import android.util.Log
import org.lsposed.hiddenapibypass.HiddenApiBypass
import org.lunaris.dolby.DolbyConstants
import org.lunaris.dolby.DolbyConstants.DsParam
import java.lang.reflect.InvocationTargetException
import java.lang.reflect.Method
import java.util.UUID

class DolbyAudioEffect(priority: Int, audioSession: Int) {

    private val effect: AudioEffect = try {
        ctor.newInstance(EFFECT_TYPE_NULL, EFFECT_TYPE_DAP, priority, audioSession)
    } catch (e: InvocationTargetException) {
        // Usually: the Dolby DAP effect is missing from this device's vendor audio_effects
        Log.e(TAG, "Dolby DAP effect ($EFFECT_TYPE_DAP) is not available", e.targetException)
        throw (e.targetException as? RuntimeException ?: RuntimeException(e.targetException))
    }

    var enabled: Boolean
        get() = effect.enabled
        set(value) {
            effect.setEnabled(value)
        }

    var dsOn: Boolean
        get() = getIntParam(EFFECT_PARAM_ENABLE) == 1
        set(value) {
            setIntParam(EFFECT_PARAM_ENABLE, if (value) 1 else 0)
            enabled = value
        }

    var profile: Int
        get() = getIntParam(EFFECT_PARAM_PROFILE)
        set(value) {
            setIntParam(EFFECT_PARAM_PROFILE, value)
        }

    fun hasControl(): Boolean = effect.hasControl()

    fun release() = effect.release()

    private fun setParameter(param: Int, value: ByteArray): Int =
        invoke(mSetParameter, param, value)

    private fun getParameter(param: Int, value: ByteArray): Int =
        invoke(mGetParameter, param, value)

    private fun invoke(m: Method, param: Int, value: ByteArray): Int = try {
        m.invoke(effect, param, value) as Int
    } catch (e: InvocationTargetException) {
        throw (e.targetException as? RuntimeException ?: RuntimeException(e.targetException))
    }

    private fun setIntParam(param: Int, value: Int) {
        DolbyConstants.dlog(TAG, "setIntParam($param, $value)")
        val buf = ByteArray(12)
        int32ToByteArray(param, buf, 0)
        int32ToByteArray(1, buf, 4)
        int32ToByteArray(value, buf, 8)
        checkStatus(setParameter(EFFECT_PARAM_CPDP_VALUES, buf))
    }

    private fun getIntParam(param: Int): Int {
        val buf = ByteArray(12)
        int32ToByteArray(param, buf, 0)
        checkStatus(getParameter(EFFECT_PARAM_CPDP_VALUES + param, buf))
        return byteArrayToInt32(buf).also {
            DolbyConstants.dlog(TAG, "getIntParam($param): $it")
        }
    }

    fun resetProfileSpecificSettings(profile: Int = this.profile) {
        DolbyConstants.dlog(TAG, "resetProfileSpecificSettings: profile=$profile")
        setIntParam(EFFECT_PARAM_RESET_PROFILE_SETTINGS, profile)
    }

    fun setDapParameter(param: DsParam, values: IntArray, profile: Int = this.profile) {
        DolbyConstants.dlog(TAG, "setDapParameter: profile=$profile param=$param")
        val length = values.size
        val buf = ByteArray((length + 4) * 4)
        int32ToByteArray(EFFECT_PARAM_SET_PROFILE_PARAMETER, buf, 0)
        int32ToByteArray(length + 1, buf, 4)
        int32ToByteArray(profile, buf, 8)
        int32ToByteArray(param.id, buf, 12)
        int32ArrayToByteArray(values, buf, 16)
        checkStatus(setParameter(EFFECT_PARAM_CPDP_VALUES, buf))
    }

    fun setDapParameter(param: DsParam, enable: Boolean, profile: Int = this.profile) =
        setDapParameter(param, intArrayOf(if (enable) 1 else 0), profile)

    fun setDapParameter(param: DsParam, value: Int, profile: Int = this.profile) =
        setDapParameter(param, intArrayOf(value), profile)

    fun getDapParameter(param: DsParam, profile: Int = this.profile): IntArray {
        DolbyConstants.dlog(TAG, "getDapParameter: profile=$profile param=$param")
        val length = param.length
        val buf = ByteArray((length + 2) * 4)
        val p = (param.id shl 16) + (profile shl 8) + EFFECT_PARAM_GET_PROFILE_PARAMETER
        checkStatus(getParameter(p, buf))
        return byteArrayToInt32Array(buf, length)
    }

    fun getDapParameterBool(param: DsParam, profile: Int = this.profile): Boolean =
        getDapParameter(param, profile)[0] == 1

    fun getDapParameterInt(param: DsParam, profile: Int = this.profile): Int =
        getDapParameter(param, profile)[0]

    companion object {
        private const val TAG = "DolbyAudioEffect"

        // Value of AudioEffect.EFFECT_TYPE_NULL (@hide)
        private val EFFECT_TYPE_NULL = UUID.fromString("ec7178ec-e5e1-4432-a3f4-4657e6795210")
        private val EFFECT_TYPE_DAP = UUID.fromString("9d4921da-8225-4f29-aefa-39537a04bcaa")

        private const val EFFECT_PARAM_ENABLE = 0
        private const val EFFECT_PARAM_CPDP_VALUES = 5
        private const val EFFECT_PARAM_PROFILE = 0xA000000
        private const val EFFECT_PARAM_SET_PROFILE_PARAMETER = 0x1000000
        private const val EFFECT_PARAM_GET_PROFILE_PARAMETER = 0x1000005
        private const val EFFECT_PARAM_RESET_PROFILE_SETTINGS = 0xC000000

        init {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                runCatching { HiddenApiBypass.addHiddenApiExemptions("Landroid/media/audiofx/") }
                    .onFailure { Log.w(TAG, "HiddenApiBypass failed", it) }
            }
        }

        private val ctor = AudioEffect::class.java.getDeclaredConstructor(
            UUID::class.java, UUID::class.java, Int::class.javaPrimitiveType, Int::class.javaPrimitiveType
        ).apply { isAccessible = true }

        private val mSetParameter: Method = AudioEffect::class.java.getDeclaredMethod(
            "setParameter", Int::class.javaPrimitiveType, ByteArray::class.java
        ).apply { isAccessible = true }

        private val mGetParameter: Method = AudioEffect::class.java.getDeclaredMethod(
            "getParameter", Int::class.javaPrimitiveType, ByteArray::class.java
        ).apply { isAccessible = true }

        // Same as AudioEffect.checkStatus() (@hide)
        private fun checkStatus(status: Int) {
            if (status >= 0) return
            when (status) {
                AudioEffect.ERROR_BAD_VALUE ->
                    throw IllegalArgumentException("AudioEffect: bad parameter value")
                AudioEffect.ERROR_INVALID_OPERATION ->
                    throw UnsupportedOperationException("AudioEffect: invalid parameter operation")
                else -> throw RuntimeException("AudioEffect: set/get parameter error ($status)")
            }
        }

        private fun int32ToByteArray(value: Int, dst: ByteArray, index: Int) {
            var idx = index
            dst[idx++] = (value and 0xff).toByte()
            dst[idx++] = ((value ushr 8) and 0xff).toByte()
            dst[idx++] = ((value ushr 16) and 0xff).toByte()
            dst[idx] = ((value ushr 24) and 0xff).toByte()
        }

        private fun byteArrayToInt32(ba: ByteArray): Int {
            return ((ba[3].toInt() and 0xff) shl 24) or
                    ((ba[2].toInt() and 0xff) shl 16) or
                    ((ba[1].toInt() and 0xff) shl 8) or
                    (ba[0].toInt() and 0xff)
        }

        private fun int32ArrayToByteArray(src: IntArray, dst: ByteArray, index: Int) {
            var idx = index
            for (x in src) {
                dst[idx++] = (x and 0xff).toByte()
                dst[idx++] = ((x ushr 8) and 0xff).toByte()
                dst[idx++] = ((x ushr 16) and 0xff).toByte()
                dst[idx++] = ((x ushr 24) and 0xff).toByte()
            }
        }

        private fun byteArrayToInt32Array(ba: ByteArray, dstLength: Int): IntArray {
            val srcLength = ba.size shr 2
            val dst = IntArray(dstLength.coerceAtMost(srcLength))
            for (i in dst.indices) {
                dst[i] = ((ba[i * 4 + 3].toInt() and 0xff) shl 24) or
                        ((ba[i * 4 + 2].toInt() and 0xff) shl 16) or
                        ((ba[i * 4 + 1].toInt() and 0xff) shl 8) or
                        (ba[i * 4].toInt() and 0xff)
            }
            return dst
        }
    }
}
