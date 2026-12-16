<img src="App/Assets.xcassets/AppIcon.appiconset/Icon.png" width="64" height="64" alt="Sign Pro Max app icon with a mint checkmark inside a seal">

# Sign Pro Max

Sign an IPA on your Mac and AirDrop it to your iPhone. You can also sign directly on iPhone or iPad. Your certificate and password stay on the device doing the signing.

**[Download the Xcode source ZIP](https://github.com/koptii/Sign-Pro-Max/archive/refs/heads/main.zip)** · [What’s new](#whats-new)

Requires **macOS 14 or later** on Apple silicon or Intel, or **iOS or iPadOS 17 or later**. This repository currently provides source code. The ZIP needs to be built in Xcode.

## Install Sign Pro Max

**Mac** — Build the app in Xcode or use the Mac build script below. Unzip the resulting `SignProMax-macOS.zip` and open Sign Pro Max. The local build is ad hoc signed and hasn’t been notarized by Apple.

**iPhone and iPad** — For your first install, open `SignProMax.xcodeproj` in Xcode on a Mac. Select your development team, connect your device, choose it as the destination and press **Run**. If you already have Sign Pro Max on your Mac, you can also use it to sign `SignProMax-unsigned.ipa` with your certificate and profile, then install the signed copy with a compatible installer.

## Sign your app

1. Tap **Choose IPA** and select an unencrypted app you built or trust.
2. Choose your **Certificate** (.p12 or .pfx). Enter its export password if it has one. Keep your certificate and password private.
3. Choose a **Provisioning profile** (.mobileprovision) that covers the app, the certificate and your device.
4. If the IDs differ, choose **Use profile ID**. With a wildcard like `com.example.*`, you can enter a matching ID such as `com.example.Reader`.
5. Choose **Sign IPA**. On Mac, use **AirDrop to iPhone** and select your phone or choose **Save As**. On iPhone or iPad, choose **Save or share IPA**.

AirDrop sends the file. Use a compatible installer to install it. Some installers sign the app again with their own profile.

## What’s new

Version 1.1 adds Mac support, AirDrop and bundle ID replacement. Sign Pro Max checks the new ID, preserves allowed capabilities and signs compatible extensions separately.

## Common questions

**Will my original change?** No. Changes affect the signed copy. A different ID can make iOS treat it as a different app with separate data and keychain access. Save your result before clearing the session.

**Why won’t my widget sign?** Its ID must start with the new app ID plus a dot. The profile must cover both IDs, or the widget must include a compatible profile for its new ID and the same signing identity. Sign Pro Max stops if a required capability isn’t allowed.

**What can I sign?** Use trusted, unencrypted device builds up to 2 GB compressed and unpacked. Companion Watch apps, nested apps, symbolic links and DER-only entitlements aren’t supported.

**Does a signed app always install?** No. The app checks profile signature integrity, dates, ID coverage, certificate membership and permissions. It can’t verify Apple’s trust chain, revocation or your phone’s registration. Check that the device is authorized for every profile.

<details>
<summary>Build and test</summary>

Open SignProMax.xcodeproj in Xcode and choose the shared SignProMax scheme. For device testing, select your development team. Swift Package Manager downloads ZIPFoundation and the pinned OpenSSL binary.

With Xcode selected, run `Scripts/Mac.sh` to create `build/SignProMax-macOS.zip`. Run `Scripts/Test.sh` to generate a temporary local certificate chain, profile and device app with a framework and widget. Pass a path to an unsigned CPU Pro Max IPA to exercise ID replacement with that app. The test checks the output with codesign against explicit fixture identifiers. It does not establish Apple trust or test device installation.

Run `Scripts/Package.sh` for the unsigned device Release build in `build/SignProMax-unsigned.ipa`. To regenerate the icon, run `swift Scripts/Icon.swift`.

</details>

## Credits

The signing core uses [zsign](https://github.com/zhlynn/zsign/tree/9299685bab7ef99827e06e5dfda93af747386590) under its [MIT license](Engine/LICENSE-zsign). The included subset adds a Swift bridge, per-bundle profile selection, certificate checks, quieter logging and resource cleanup, and removes the desktop requirements viewer. [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) handles IPA files. [OpenSSL](https://github.com/krzyzanowskim/OpenSSL) supplies cryptography. See [third-party notices](App/Notices.txt).
