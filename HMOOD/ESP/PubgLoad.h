// HMOOD__TG@i_8_f
 

 
 
 
 
 
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN


@interface ImGuiLoad : NSObject
+ (instancetype)share;

- (void)show;
- (void)initTapGes;
- (void)setLicenseInputVisible:(BOOL)visible;
- (NSString *)licenseInputText;


- (void)updateMenuIconAlpha:(float)alpha;
@end

FOUNDATION_EXPORT void WOLFSetLicenseInputVisible(BOOL visible);
FOUNDATION_EXPORT NSString *WOLFGetLicenseInputText(void);

NS_ASSUME_NONNULL_END
