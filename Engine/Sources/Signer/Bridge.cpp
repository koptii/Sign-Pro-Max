#include "Signer.h"
#include "bundle.h"

int decodeProfile(const char *profile, const char *output) {
    string data, content;
    return ZFile::ReadFile(profile, data) && ZSignAsset::GetCMSContent(data, content)
        && ZFile::WriteFile(output, content);
}

int signBundle(const char *folder, const char *key, const char *directory,
               int count, const char *password) {
    list<ZSignAsset> assets;
    if (count < 1) return -1;
    for (int index = 0; index < count; ++index) {
        const string base = string(directory) + "/" + to_string(index);
        assets.emplace_back();
        auto &asset = assets.back();
        if (!asset.Init("", key, base + ".mobileprovision", base + ".plist",
                        password, false, true, false)) return index + 1;
        if (!ZFile::ReadFile((base + ".id").c_str(), asset.targetBundleID) ||
            asset.targetBundleID.empty()) return -1;
    }
    ZBundle bundle;
    return bundle.SignFolder(&assets, folder, "", "", "", {}, {}, true, false, false) ? 0 : -1;
}
