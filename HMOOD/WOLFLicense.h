#pragma once
#ifdef __cplusplus
extern "C" {
#endif
void WOLFLicenseStart(void);
bool WOLFLicenseIsReady(void);
bool WOLFLicenseIsChecking(void);
const char *WOLFLicenseMessage(void);
const char *WOLFLicenseCurrentKey(void);
const char *WOLFLicenseExpiry(void);
void WOLFLicenseSubmit(const char *key);
#ifdef __cplusplus
}
#endif
