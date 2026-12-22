// HMOOD App Store identity spoof (bundle id / entitlements / cert / cryptid / receipt).
// Toggleable from the Memory page of the menu.

#ifndef HMOOD_APPSTORE_SPOOF_H
#define HMOOD_APPSTORE_SPOOF_H

#import <Foundation/Foundation.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

// Bound to the Memory page switch.
extern bool AppStoreSpoofEnabled;

void  HMOODStoreSpoofSetEnabled(BOOL enabled);
BOOL  HMOODStoreSpoofIsEnabled(void);
BOOL  HMOODStoreSpoofIsActive(void);      // enabled + hooks installed + live checks pass
void  HMOODStoreSpoofTick(void);          // cheap, call once per frame

// Live checks ("does it actually work").
BOOL  HMOODStoreSpoofBundleOK(void);
BOOL  HMOODStoreSpoofInfoOK(void);
BOOL  HMOODStoreSpoofEntitlementOK(void);
BOOL  HMOODStoreSpoofCertOK(void);
BOOL  HMOODStoreSpoofReceiptOK(void);
BOOL  HMOODStoreSpoofCryptidOK(void);

int   HMOODStoreSpoofHookedCount(void);
int   HMOODStoreSpoofTotalHooks(void);

const char *HMOODStoreSpoofStatusLine(void);   // short text for the page row
const char *HMOODStoreSpoofTargetBundle(void); // "com.tencent.ig"
const char *HMOODStoreSpoofTargetTeam(void);   // team id used for spoofing

// Optional: override the spoofed identity at runtime (also persisted in NSUserDefaults,
// keys: HMOODStoreSpoofBundleID / HMOODStoreSpoofTeamID / HMOODStoreSpoofCertSummary).
void  HMOODStoreSpoofSetIdentity(const char *bundleId, const char *teamId, const char *certSummary);

#ifdef __cplusplus
}
#endif

#endif
