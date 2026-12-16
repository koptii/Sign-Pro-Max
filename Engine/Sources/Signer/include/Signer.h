#pragma once
#ifdef __cplusplus
extern "C" {
#endif
int signBundle(const char *folder, const char *key, const char *directory,
               int count, const char *password);
int decodeProfile(const char *profile, const char *output);
#ifdef __cplusplus
}
#endif
