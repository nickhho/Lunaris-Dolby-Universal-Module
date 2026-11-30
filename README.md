# Lunaris Dolby Universal

**By Yudharn**

A universal port of **LunarisDolby** ([packages_apps_DolbyUI](https://github.com/kingD2N/packages_apps_DolbyUI))
as a **KernelSU / Magisk / APatch** module, so it can be installed on any ROM without being built into it.

> The DolbyUI source repo is **never modified**. The workflow only *checks out* (reads) that source,
> copies it into `app/src/main`, and patches **the copy**.

## Device requirements

| Requirement | Notes |
|---|---|
| Android 13+ (API 33) | Uses the public `AudioManager.getAudioDevicesForAttributes()` |
| **Dolby DAP** effect in vendor | UUID `9d4921da-8225-4f29-aefa-39537a04bcaa` (e.g. `libswdap.so` + an `audio_effects.xml` entry). Common on Xiaomi/POCO, OnePlus, Realme vendors, etc. |
| Root | Magisk 20.4+, KernelSU (newer versions: install a mount metamodule such as *meta-overlayfs*), or APatch |

This module is **only a UI/controller**. If the vendor has no Dolby blobs, the installer warns you and
cancels automatically (press Vol+ to install anyway).

## What changes compared to the ROM build

The original app is built with `platform_apis`, `certificate: "platform"` and `sharedUserId=android.uid.system`.
That can't work universally (every ROM has its own platform key), so:

| Problem | Solution |
|---|---|
| `sharedUserId` system + platform key | Removed; the APK is installed as a **priv-app** signed with your own key |
| `AudioEffect(UUID,UUID,int,int)`, `setParameter/getParameter(int,byte[])` (`@hide`) | `overlay/.../DolbyAudioEffect.kt`: same API, called via reflection + [HiddenApiBypass](https://github.com/LSPosed/AndroidHiddenApiBypass) |
| `getDevicesForAttributes()`, `AudioPlaybackConfiguration.isActive` (`@SystemApi`) | Extensions with the same names in `overlay/.../AudioCompatExt.kt`, so the original files stay unmodified |
| `VibrationEffect.EFFECT_TEXTURE_TICK` (`@hide`) | Replaced with the literal `21` in the copied source |
| Global effect (session 0) | Adds `MODIFY_AUDIO_SETTINGS` |
| Clash with the ROM's built-in Dolby | applicationId `org.lunaris.dolby.universal`; the installer offers to hide the ROM's `org.lunaris.dolby` |
| Access the system uid used to get for free | `service.sh`: `appops GET_USAGE_STATS`, notification listener access, deviceidle whitelist |

## Building with GitHub Actions

1. Create a new repo and push the contents of this folder.
2. (Recommended) Add these under **Settings → Secrets and variables → Actions**:

   | Secret | Value |
   |---|---|
   | `KEYSTORE_BASE64` | `base64 -w0 release.jks` |
   | `KEYSTORE_PASSWORD` | keystore password |
   | `KEY_ALIAS` | key alias |
   | `KEY_PASSWORD` | key password (may be empty = same as the keystore) |

   Creating a keystore:
   ```sh
   keytool -genkeypair -v -keystore release.jks -alias dolby -keyalg RSA -keysize 4096 -validity 10000
   base64 -w0 release.jks   # paste into the KEYSTORE_BASE64 secret
   ```
   Without the secrets the APK is signed with a random debug key on every build (it still works,
   but the signature changes every release). **Never commit the keystore to the repo**: anyone holding
   the key could ship an "update" to this priv-app.

3. **Actions → Build Lunaris Dolby Universal → Run workflow**.
   Inputs: upstream repo/branch, version and versionCode (optional), and tick *release*.
   To build from the Gurinbone source, set `upstream_repo` to `Gurinbone/packages_apps_DolbyUI`.
4. Output: an artifact plus a GitHub Release containing only
   `LunarisDolby-Universal-<version>.zip`. The APK, `update.json`, and changelog stay in the Actions
   artifact; the release notes still show the changelog text.

## Building locally

```sh
git clone --depth 20 https://github.com/kingD2N/packages_apps_DolbyUI upstream
bash scripts/prepare_source.sh upstream
./gradlew assembleRelease
bash scripts/make_module.sh app/build/outputs/apk/release/app-release.apk v1.0 1 out
```

## Layout

```
.github/workflows/build.yml   CI workflow
app/build.gradle.kts          Gradle project (source filled in by prepare_source.sh)
overlay/java/...              replacement/extra files for the universal port
scripts/prepare_source.sh     copy + patch the upstream source (fails if a patch no longer applies)
scripts/make_module.sh        assemble the zip + privileged permission check (anti-bootloop)
module/                       module template (customize.sh, service.sh, uninstall.sh, META-INF)
```

If upstream adds a new permission, `make_module.sh` **fails** until that permission is classified
(privileged → add it to `PRIV_PERMS` so it gets whitelisted). This prevents bootloops on ROMs with
`ro.control_privapp_permissions=enforce`.

## Updating from KernelSU / Magisk

Every release build writes `update.json` to the root of `main`. The installed module points
`updateJson` at:

```
https://raw.githubusercontent.com/yudharn/Lunaris-Dolby-Universal-Module/main/update.json
```

The root manager compares `versionCode` with the installed module and offers the new release zip
directly. No need to reinstall manually: open the module in KernelSU / Magisk / APatch and tap
**Update**.

## Troubleshooting

- App force-closes on launch → the DAP effect could not be created. Check `logcat -s DolbyAudioEffect AudioFlinger`.
- Service log: `/data/adb/modules/lunaris_dolby_universal/service.log`.
- Check the effect is registered: `dumpsys media.audio_flinger | grep -i 9d4921da`.

## Credits

Module & universal port: **Yudharn**

LunarisDolby sources:
- [kingD2N/packages_apps_DolbyUI](https://github.com/kingD2N/packages_apps_DolbyUI): main source (workflow default)
- [Gurinbone/packages_apps_DolbyUI](https://github.com/Gurinbone/packages_apps_DolbyUI)
- [Ghosuto/hardware_dolby](https://github.com/Ghosuto/hardware_dolby): original Dolby stack & LunarisDolby
- [Pong-Development/hardware_dolby](https://github.com/Pong-Development/hardware_dolby): LunarisDolby Manager
- [swiitch-OFF-Lab/packages_apps_DolbyUI](https://github.com/swiitch-OFF-Lab/packages_apps_DolbyUI): LunarisDolby Manager

LunarisDolby contributors: Ghost ([@Ghosuto](https://github.com/Ghosuto)), Adithya R ([@adithya2306](https://github.com/adithya2306)),
Kenway ([@kenway214](https://github.com/kenway214)), tranQuila ([@MrTopia](https://github.com/MrTopia)),
Pablo Escobar ([@pabloescobar-reborn](https://github.com/pabloescobar-reborn)).

Copyright © Paranoid Android, Lunaris AOSP, The LineageOS Project, crDroid Android Project.
Licensed under Apache-2.0.

Library: [AndroidHiddenApiBypass](https://github.com/LSPosed/AndroidHiddenApiBypass) (LSPosed, Apache-2.0).

## License

Apache License 2.0. See [LICENSE](LICENSE).
