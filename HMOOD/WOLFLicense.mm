#import <Foundation/Foundation.h>
#import "WOLFLicense.h"
#include <atomic>
#include <string>

static NSString * const kWolfLicenseURL = @"https://fragrant-truth-7826.deraate6.workers.dev";
static NSString * const kWolfSavedKey = @"WOLFLicenseKey";
static NSString * const kWolfDeviceID = @"WOLFDeviceID";
static std::atomic_bool gWolfReady(false);
static std::atomic_bool gWolfChecking(false);
static NSString *gWolfMessage = @"Enter your license key";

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

void WOLFLicenseSubmit(const char *key) {
    if (!key) return;
    NSString *value = [NSString stringWithUTF8String:key];
    if (value.length > 128) {
        gWolfMessage = @"License key is too long";
        return;
    }
    WolfSendLicenseRequest(value, YES);
}
