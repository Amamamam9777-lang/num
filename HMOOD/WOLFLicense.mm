#import <Foundation/Foundation.h>
#import "WOLFLicense.h"
#include <atomic>
#include <string>

static NSString * const kWolfLicenseURL = OBF_NSSTRING @"https://fragrant-truth-7826.deraate6.workers.dev";
static NSString * const kWolfSavedKey = OBF_NSSTRING @"WOLFLicenseKey";
static NSString * const kWolfDeviceID = OBF_NSSTRING @"WOLFDeviceID";
static std::atomic_bool gWolfReady(false);
static std::atomic_bool gWolfChecking(false);
static NSString *gWolfMessage = @"Enter your license key";
static NSString *gWolfExpiry = @"";

static NSString *WolfExpiryString(id object) {
    if (![object isKindOfClass:NSDictionary.class]) return @"";
    NSDictionary *dict = (NSDictionary *)object;
    id raw = nil;
    for (NSString *name in @[@"expires_at", @"expiresAt", @"expires", @"expiry",
                              @"expiration", @"valid_until", @"validUntil", @"expiry_date",
                              @"expiration_date", @"expire_at", @"expireAt", @"expires_on", @"valid_to"]) {
        raw = dict[name];
        if (raw && raw != [NSNull null]) break;
        raw = nil;
    }
    if (!raw && [dict[@"license"] isKindOfClass:NSDictionary.class])
        return WolfExpiryString(dict[@"license"]);
    if (!raw) return @"";
    if ([raw isKindOfClass:NSNumber.class]) {
        NSTimeInterval seconds = [raw doubleValue];
        if (seconds > 0 && seconds < 100000000000.0) {
            NSDateFormatter *formatter = [NSDateFormatter new];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.timeZone = NSTimeZone.localTimeZone;
            formatter.dateFormat = @"yyyy-MM-dd HH:mm";
            return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:seconds]] ?: @"";
        }
    }
    if ([raw isKindOfClass:NSString.class]) {
        NSString *value = (NSString *)raw;
        if (value.length == 0) return @"";
        NSScanner *scanner = [NSScanner scannerWithString:value];
        double numericExpiry = 0;
        if ([scanner scanDouble:&numericExpiry] && scanner.isAtEnd &&
            numericExpiry > 0 && numericExpiry < 100000000000.0) {
            NSDateFormatter *formatter = [NSDateFormatter new];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.timeZone = NSTimeZone.localTimeZone;
            formatter.dateFormat = @"yyyy-MM-dd HH:mm";
            return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:numericExpiry]] ?: value;
        }
        // Preserve server-provided human-readable expiry if it is not ISO-8601.
        NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
        NSDate *date = [iso dateFromString:value];
        if (date) {
            NSDateFormatter *formatter = [NSDateFormatter new];
            formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
            formatter.timeZone = NSTimeZone.localTimeZone;
            formatter.dateFormat = @"yyyy-MM-dd HH:mm";
            return [formatter stringFromDate:date] ?: value;
        }
        return value;
    }
    return @"";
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
    gWolfMessage = @"Checking license...";
    NSDictionary *body = @{@"key": key, @"device_id": WolfDeviceIdentifier()};
    NSError *jsonError = nil;
    NSData *payload = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonError];
    if (!payload || jsonError) {
        gWolfChecking.store(false);
        gWolfMessage = @"Could not prepare request";
        return;
    }

    NSURL *url = [NSURL URLWithString:[kWolfLicenseURL stringByAppendingString:@"/activate"]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:15.0];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = payload;

    [[[NSURLSession sharedSession] dataTaskWithRequest:request
                                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            gWolfChecking.store(false);
            if (error || !data) {
                gWolfReady.store(false);
                gWolfMessage = @"Network error. Try again.";
                return;
            }
            NSError *parseError = nil;
            id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:&parseError];
            BOOL ok = [object isKindOfClass:NSDictionary.class] &&
                      [[object objectForKey:@"ok"] respondsToSelector:@selector(boolValue)] &&
                      [[object objectForKey:@"ok"] boolValue];
            if (ok) {
                gWolfReady.store(true);
                gWolfMessage = @"License activated";
                NSString *expiry = WolfExpiryString(object);
                if (expiry.length > 0) {
                    gWolfExpiry = expiry;
                    [NSUserDefaults.standardUserDefaults setObject:expiry forKey:@"WOLFLicenseExpiry"];
                    [NSUserDefaults.standardUserDefaults synchronize];
                } else {
                    gWolfExpiry = [NSUserDefaults.standardUserDefaults stringForKey:@"WOLFLicenseExpiry"] ?: @"";
                }
                if (saveOnSuccess) {
                    [NSUserDefaults.standardUserDefaults setObject:key forKey:kWolfSavedKey];
                    [NSUserDefaults.standardUserDefaults synchronize];
                }
            } else {
                gWolfReady.store(false);
                NSString *reason = [object isKindOfClass:NSDictionary.class] ? [object objectForKey:@"error"] : nil;
                gWolfMessage = reason.length ? [NSString stringWithFormat:@"License: %@", reason] : @"Invalid server response";
                if ([reason isEqualToString:@"revoked"] || [reason isEqualToString:@"expired"] ||
                    [reason isEqualToString:@"device_mismatch"] || [reason isEqualToString:@"invalid_key"]) {
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:kWolfSavedKey];
                    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"WOLFLicenseExpiry"];
                    gWolfExpiry = @"";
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
    return gWolfMessage.UTF8String ?: "Enter your license key";
}

const char *WOLFLicenseCurrentKey(void) {
    NSString *key = [NSUserDefaults.standardUserDefaults stringForKey:kWolfSavedKey] ?: @"";
    return key.UTF8String ?: "";
}

const char *WOLFLicenseExpiry(void) {
    if (gWolfExpiry.length == 0)
        gWolfExpiry = [NSUserDefaults.standardUserDefaults stringForKey:@"WOLFLicenseExpiry"] ?: @"";
    return gWolfExpiry.UTF8String ?: "";
}

void WOLFLicenseSubmit(const char *key) {
    if (!key) return;
    NSString *value = [NSString stringWithUTF8String:key];
    if (value.length > 128) {
        gWolfMessage = @"License key is too long";
        return;
    }
    WolfSendLicenseRequest(value, YES);
}
