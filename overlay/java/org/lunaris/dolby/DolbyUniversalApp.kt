/*
 * SPDX-License-Identifier: Apache-2.0
 *
 * Extra Application for the universal port (By Yudharn): opens hidden-API exemptions as early
 * as possible (before any service/receiver runs), replacing the system-uid privileges of the ROM build.
 */

package org.lunaris.dolby

import android.app.Application
import android.content.Context
import android.util.Log
import org.lsposed.hiddenapibypass.HiddenApiBypass

class DolbyUniversalApp : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        runCatching { HiddenApiBypass.addHiddenApiExemptions("Landroid/media/") }
            .onFailure { Log.w("DolbyUniversal", "HiddenApiBypass failed", it) }
    }
}
