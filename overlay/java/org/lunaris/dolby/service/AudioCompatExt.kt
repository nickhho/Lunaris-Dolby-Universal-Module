/*
 * SPDX-License-Identifier: Apache-2.0
 * Extensions named exactly like the @SystemApi calls, so the original
 * DolbyEffectService.kt and HdrVideoProfileController.kt can be compiled against the public SDK unmodified.
 */

package org.lunaris.dolby.service

import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import org.lunaris.dolby.audio.AudioCompat

internal fun AudioManager.getDevicesForAttributes(attrs: AudioAttributes): List<AudioDeviceInfo> =
    AudioCompat.devicesForAttributes(this, attrs)

internal val AudioPlaybackConfiguration.isActive: Boolean
    get() = AudioCompat.isActive(this)
