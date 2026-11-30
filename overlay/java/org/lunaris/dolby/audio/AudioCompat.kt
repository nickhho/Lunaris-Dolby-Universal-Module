/*
 * SPDX-License-Identifier: Apache-2.0
 *
 * Replacements for @SystemApi calls used by the original source (which was built with
 * platform_apis + the system uid). Everything here uses public APIs or safe reflection.
 */

package org.lunaris.dolby.audio

import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.util.Log
import java.lang.reflect.Method

object AudioCompat {
    private const val TAG = "DolbyAudioCompat"

    /** Replacement for AudioManager.getDevicesForAttributes() (@SystemApi) -> public API since Android 13. */
    fun devicesForAttributes(am: AudioManager, attrs: AudioAttributes): List<AudioDeviceInfo> =
        am.getAudioDevicesForAttributes(attrs)

    // AudioPlaybackConfiguration.PLAYER_STATE_STARTED (@SystemApi)
    private const val PLAYER_STATE_STARTED = 2

    private val mIsActive: Method? = runCatching {
        AudioPlaybackConfiguration::class.java.getMethod("isActive")
    }.getOrNull()

    private val mPlayerState: Method? = runCatching {
        AudioPlaybackConfiguration::class.java.getMethod("getPlayerState")
    }.getOrNull()

    /** Replacement for AudioPlaybackConfiguration.isActive() (@SystemApi). */
    fun isActive(cfg: AudioPlaybackConfiguration): Boolean {
        mIsActive?.let { m ->
            runCatching { return m.invoke(cfg) as Boolean }
                .onFailure { Log.w(TAG, "isActive() failed", it) }
        }
        mPlayerState?.let { m ->
            runCatching { return (m.invoke(cfg) as Int) == PLAYER_STATE_STARTED }
        }
        // Last resort: treat any media playback configuration as active
        return cfg.audioAttributes.usage == AudioAttributes.USAGE_MEDIA
    }
}
