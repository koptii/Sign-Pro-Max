<img src="App/Assets.xcassets/AppIcon.appiconset/Icon.png" width="64" height="64" alt="Sign Pro Max app icon with a mint checkmark inside a seal">

# Sign Pro Max

Sign an IPA on your Mac and AirDrop it to your iPhone. You can also sign directly on iPhone or iPad. Your certificate and password stay on the device doing the signing.

**[Download for Mac (.dmg)](https://github.com/koptii/Sign-Pro-Max/releases/latest/download/SignProMax.dmg)** · **[Download for iPhone or iPad (.ipa)](https://github.com/koptii/Sign-Pro-Max/releases/latest/download/SignProMax-unsigned.ipa)** · [Release notes](https://github.com/koptii/Sign-Pro-Max/releases/latest)

Requires **macOS 14 or later** on Apple silicon or Intel, or **iOS or iPadOS 17 or later**.

## Sign in your browser

**[Sign online with Sign Pro Max Web](https://koptii-pro-max-apps.silveryrobin32.chatgpt.site/sign.html)**

Save the current unsigned Sign, CPU, Charge or Library Cleaner Pro Max IPA to Files. Choose that file, your .p12 certificate and a matching .mobileprovision profile. Enter the certificate password and select **Sign IPA**. The browser processes your files locally and doesn’t save a signing setup.

Save the signed IPA and use a compatible installer such as Apple Configurator on a Mac. Charge Pro Max needs a wildcard profile covering its widget.

Need signing files? See [Certificate Providers](https://koptii-pro-max-apps.silveryrobin32.chatgpt.site/#certificates) for Apple’s official option and clearly labeled unofficial services. Certificates can expire or be revoked. You may need to sign the app again.

**Developer Mode missing?** Install the development-signed app first. Follow the [first-time setup guide](https://koptii-pro-max-apps.silveryrobin32.chatgpt.site/#developer-mode) to find the switch, restart and confirm.

## Install Sign Pro Max

**Mac** — Open the DMG, drag Sign Pro Max into Applications and open it there. No Xcode is needed. The Mac app is locally signed and hasn’t been notarized by Apple.

**iPhone and iPad** — Use the browser steps above or save the unsigned IPA to Files and use an alternative installer. In [AltStore Classic](https://altstore.io/) or [SideStore](https://sidestore.io/), open **My Apps**, tap **+** and choose the IPA. Follow the prompts to sign and install. On a computer, you can also use [Sideloadly](https://sideloadly.io/).

## Sign your app

1. Tap **Choose IPA** and select an unencrypted app you built or trust.
2. Choose your **Certificate** (.p12 or .pfx). Enter its export password if it has one. Keep your certificate and password private.
3. Choose a **Provisioning profile** (.mobileprovision) that covers the app, the certificate and your device.
4. If the IDs differ, Sign Pro Max selects a compatible ID automatically. With a wildcard like `com.example.*`, you can enter a matching ID such as `com.example.Reader`.
5. On Mac, choose **Sign & AirDrop** and select your phone. To save a local copy, choose **Sign IPA** and **Save As**. On iPhone or iPad, choose **Save or share IPA**.

AirDrop sends the file. Use a compatible installer to install it. Some installers sign the app again with their own profile.

## What’s new

Version 1.3 adds a protected signing library for saved certificate and profile pairs. Keep separate profiles for different device groups and switch between them from the app. Version 1.2 added automatic bundle ID matching and Sign & AirDrop on Mac. Sign Pro Max checks the new ID, preserves allowed capabilities and signs compatible extensions separately.

## Save a setup for each device

After importing your certificate and profile, enter the certificate password and choose **Save certificate and profile**. Name the setup after the device, such as “My iPhone” or “Family iPad”. Use a different name for each setup. Reusing a name replaces that entry.

The certificate, password and profile are saved together in the local Keychain. For the next device, choose **Saved signing setups** before signing. Clearing a session keeps saved setups.

## Common questions

**Will my original change?** No. Changes affect the signed copy. A different ID can make iOS treat it as a different app with separate data and keychain access. Save your result before clearing the session.

**Why won’t my widget sign?** Its ID must start with the new app ID plus a dot. The profile must cover both IDs, or the widget must include a compatible profile for its new ID and the same signing identity. Sign Pro Max stops if a required capability isn’t allowed.

**What can I sign in the native app?** Use trusted, unencrypted device builds up to 2 GB compressed and unpacked. Companion Watch apps, nested apps, symbolic links and DER-only entitlements aren’t supported.

**Does a signed app always install?** No. The app checks profile signature integrity, dates, ID coverage, certificate membership and permissions. It can’t verify Apple’s trust chain, revocation or your phone’s registration. Check that the device is authorized for every profile.

<details>
<summary>Build and test</summary>

Open SignProMax.xcodeproj in Xcode and choose the shared SignProMax scheme. For device testing, select your development team. Swift Package Manager downloads ZIPFoundation and the pinned OpenSSL binary.

With Xcode selected, run `Scripts/Mac.sh` to create `build/SignProMax-macOS.zip`. Run `Scripts/Test.sh` to generate a temporary local certificate chain, profile and device app with a framework and widget. Pass a path to an unsigned CPU Pro Max IPA to exercise ID replacement with that app. The test checks the output with codesign against explicit fixture identifiers. It does not establish Apple trust or test device installation.

Run `Scripts/Package.sh` for the unsigned device Release build in `build/SignProMax-unsigned.ipa`. To regenerate the icon, run `swift Scripts/Icon.swift`.

</details>

## Credits

The signing core uses [zsign](https://github.com/zhlynn/zsign/tree/9299685bab7ef99827e06e5dfda93af747386590) under its [MIT license](Engine/LICENSE-zsign). The included subset adds a Swift bridge, per-bundle profile selection, certificate checks, quieter logging and resource cleanup, and removes the desktop requirements viewer. [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) handles IPA files. [OpenSSL](https://github.com/krzyzanowskim/OpenSSL) supplies cryptography. See [third-party notices](App/Notices.txt).
