/*
 * SPDX-License-Identifier: Apache-2.0
 * Extensions named exactly like the @SystemApi calls, so the original
 * DolbyRepository.kt can be compiled against the public SDK unmodified.
 */

package org.lunaris.dolby.data

import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import org.lunaris.dolby.audio.AudioCompat

internal fun AudioManager.getDevicesForAttributes(attrs: AudioAttributes): List<AudioDeviceInfo> =
    AudioCompat.devicesForAttributes(this, attrs)
