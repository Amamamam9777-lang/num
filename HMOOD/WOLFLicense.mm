#import <Foundation/Foundation.h>
#import "WOLFLicense.h"
#include "obfuscate_objc.h"
#include <atomic>
#include <string>

static NSString * const kWolfLicenseURL = OBF_NSSTRING("https://fragrant-truth-7826.deraate6.workers.dev");
static NSString * const kWolfSavedKey = OBF_NSSTRING("WOLFLicenseKey");
static NSString * const kWolfDeviceID = OBF_NSSTRING("WOLFDeviceID");
static std::atomic_bool gWolfReady(false);
static std::atomic_bool gWolfChecking(false);
static NSString *gWolfMessage = OBF_NSSTRING("Enter your license key");
static NSString *gWolfExpiry = OBF_NSSTRING("");

static NSString *WolfExpiryString(id object) {
    if (![object isKindOfClass:NSDictionary.class]) return OBF_NSSTRING("");
    NSDictionary *dict = (NSDictionary *)object;
    id raw = nil;
    for (NSString *name in @[OBF_NSSTRING("expires_at"), OBF_NSSTRING("expiresAt"), OBF_NSSTRING("expires"), OBF_NSSTRING("expiry"),
                              OBF_NSSTRING("expiration"), OBF_NSSTRING("valid_until"), OBF_NSSTRING("validUntil"), OBF_NSSTRING("expiry_date"),
                              OBF_NSSTRING("expiration_date"), OBF_NSSTRING("expire_at"), OBF_NSSTRING("expireAt"), OBF_NSSTRING("expires_on"), OBF_NSSTRING("valid_to")]) {
        raw = dict[name];
        if (raw && raw != [NSNull null]) break;
        raw = nil;
    }
    if (!raw && [dict[OBF_NSSTRING("license")] isKindOfClass:NSDictionary.class])
        return WolfExpiryString(dict[OBF_NSSTRING("license")]);
    if (!raw) return OBF_NSSTRING("");
    if ([raw isKindOfClass:NSNumber.class]) {
        NSTimeInterval seconds = [raw doubleValue];
        if (seconds > 0 && seconds < 100000000000.0) {
            NSDateFormatter *formatter = [NSDateFormatter new];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:OBF_NSSTRING("en_US_POSIX")];
            formatter.timeZone = NSTimeZone.localTimeZone;
            formatter.dateFormat = OBF_NSSTRING("yyyy-MM-dd HH:mm");
            return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:seconds]] ?: OBF_NSSTRING("");
        }
    }
    if ([raw isKindOfClass:NSString.class]) {
        NSString *value = (NSString *)raw;
        if (value.length == 0) return OBF_NSSTRING("");
        NSScanner *scanner = [NSScanner scannerWithString:value];
        double numericExpiry = 0;
        if ([scanner scanDouble:&numericExpiry] && scanner.isAtEnd &&
            numericExpiry > 0 && numericExpiry < 100000000000.0) {
            NSDateFormatter *formatter = [NSDateFormatter new];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:OBF_NSSTRING("en_US_POSIX")];
            formatter.timeZone = NSTimeZone.localTimeZone;
            formatter.dateFormat = OBF_NSSTRING("yyyy-MM-dd HH:mm");
            return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:numericExpiry]] ?: value;
        }
        // Preserve server-provided human-readable expiry if it is not ISO-8601.
        NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
        NSDate *date = [iso dateFromString:value];
        if (date) {
            NSDateFormatter *formatter = [NSDateFormatter new];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:OBF_NSSTRING("en_US_POSIX")];
            formatter.timeZone = NSTimeZone.localTimeZone;
            formatter.dateFormat = OBF_NSSTRING("yyyy-MM-dd HH:mm");
            return [formatter stringFromDate:date] ?: value;
        }
        return value;
    }
    return OBF_NSSTRING("");
}

static NSString *WolfDeviceIdentifier(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *identifier = [defaults stringForKey:kWolfDeviceID];
    if (identifier.length == 0) {
        identifier = NSUUID.UUID.UUIDString;
        [defaults setObject:identifier forKey:kWolfDeviceID];
        [defaults synchronize];
    }
    return identifier;
}

static void WolfSendLicenseRequest(NSString *key, BOOL saveOnSuccess) {
    if (key.length == 0 || gWolfChecking.exchange(true)) return;
    gWolfReady.store(false);
    gWolfMessage = OBF_NSSTRING("Checking license...");
    NSDictionary *body = @{OBF_NSSTRING("key"): key, OBF_NSSTRING("device_id"): WolfDeviceIdentifier()};
    NSError *jsonError = nil;
    NSData *payload = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonError];
    if (!payload || jsonError) {
        gWolfChecking.store(false);
        gWolfMessage = OBF_NSSTRING("Could not prepare request");
        return;
    }

    NSURL *url = [NSURL URLWithString:[kWolfLicenseURL stringByAppendingString:OBF_NSSTRING("/activate")]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:15.0];
    request.HTTPMethod = OBF_NSSTRING("POST");
    [request setValue:OBF_NSSTRING("application/json") forHTTPHeaderField:OBF_NSSTRING("Content-Type")];
    request.HTTPBody = payload;

    [[[NSURLSession sharedSession] dataTaskWithRequest:request
                                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            gWolfChecking.store(false);
            if (error || !data) {
                gWolfReady.store(false);
                gWolfMessage = OBF_NSSTRING("Network error. Try again.");
                return;
            }
            NSError *parseError = nil;
            id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:&parseError];
            BOOL ok = [object isKindOfClass:NSDictionary.class] &&
                      [[object objectForKey:OBF_NSSTRING("ok")] respondsToSelector:@selector(boolValue)] &&
                      [[object objectForKey:OBF_NSSTRING("ok")] boolValue];
            if (ok) {
                gWolfReady.store(true);
                gWolfMessage = OBF_NSSTRING("License activated");
                NSString *expiry = WolfExpiryString(object);
                if (expiry.length > 0) {
                    gWolfExpiry = expiry;
                    [NSUserDefaults.standardUserDefaults setObject:expiry forKey:OBF_NSSTRING("WOLFLicenseExpiry")];
                    [NSUserDefaults.standardUserDefaults synchronize];
                } else {
                    gWolfExpiry = [NSUserDefaults.standardUserDefaults stringForKey:OBF_NSSTRING("WOLFLicenseExpiry")] ?: OBF_NSSTRING("");
                }
                if (saveOnSuccess) {
                    [NSUserDefaults.standardUserDefaults setObject:key forKey:kWolfSavedKey];
                    [NSUserDefaults.standardUserDefaults synchronize];
                }
            } else {
                gWolfReady.store(false);
                NSString *reason = [object isKindOfClass:NSDictionary.class] ? [object objectForKey:OBF_NSSTRING("error")] : nil;
                gWolfMessage = reason.length ? [NSString stringWithFormat:OBF_NSSTRING("License: %@"), reason] : OBF_NSSTRING("Invalid server response");
                if ([reason isEqualToString:OBF_NSSTRING("revoked")] || [reason isEqualToString:OBF_NSSTRING("expired")] ||
                    [reason isEqualToString:OBF_NSSTRING("device_mismatch")] || [reason isEqualToString:OBF_NSSTRING("invalid_key")]) {
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:kWolfSavedKey];
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:OBF_NSSTRING("WOLFLicenseExpiry")];
                    gWolfExpiry = OBF_NSSTRING("");
                    [NSUserDefaults.standardUserDefaults synchronize];
                }
            }
        });
    }] resume];
}

void WOLFLicenseStart(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:kWolfSavedKey];
        if (saved.length) WolfSendLicenseRequest(saved, NO);
    });
}

bool WOLFLicenseIsReady(void) { return gWolfReady.load(); }
bool WOLFLicenseIsChecking(void) { return gWolfChecking.load(); }

const char *WOLFLicenseMessage(void) {
    return gWolfMessage.UTF8String ?: OBFUSCATE("Enter your license key");
}

const char *WOLFLicenseCurrentKey(void) {
    NSString *key = [NSUserDefaults.standardUserDefaults stringForKey:kWolfSavedKey] ?: OBF_NSSTRING("");
    return key.UTF8String ?: "";
}

const char *WOLFLicenseExpiry(void) {
    if (gWolfExpiry.length == 0)
        gWolfExpiry = [NSUserDefaults.standardUserDefaults stringForKey:OBF_NSSTRING("WOLFLicenseExpiry")] ?: OBF_NSSTRING("");
    return gWolfExpiry.UTF8String ?: "";
}

void WOLFLicenseSubmit(const char *key) {
    if (!key) return;
    NSString *value = [NSString stringWithUTF8String:key];
    if (value.length > 128) {
        gWolfMessage = OBF_NSSTRING("License key is too long");
        return;
    }
    WolfSendLicenseRequest(value, YES);
}
