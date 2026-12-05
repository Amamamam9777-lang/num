// HMOOD__TG@i_8_f
 

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface HideFunsion : NSObject

+ (instancetype)sharedManager;

 
- (void)addView:(UIView *)view
     isStreaming:(BOOL)streaming
  MenDeal:(BOOL)MenDeal;

// Places auxiliary UIKit overlays in the protected view while STREAM is enabled.
- (void)addOverlayView:(UIView *)overlay
              hostView:(UIView *)hostView
           isStreaming:(BOOL)streaming;

@end

NS_ASSUME_NONNULL_END
