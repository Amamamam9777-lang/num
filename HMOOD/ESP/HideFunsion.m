// HMOOD__TG@i_8_f
 

#import "HideFunsion.h"
#import "HeeeNoScreenShotView.h"

@implementation HideFunsion {
    HeeeNoScreenShotView *_hideesp;
    BOOL _hasInteractiveOverlay;
}

+ (instancetype)sharedManager {
    static HideFunsion *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[HideFunsion alloc] initPrivate];
    });
    return sharedInstance;
}

 
- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _hideesp = [[HeeeNoScreenShotView alloc] initWithFrame:[UIScreen mainScreen].bounds];
        [[UIApplication sharedApplication].windows[0].rootViewController.view addSubview:_hideesp];
        _hideesp.userInteractionEnabled = YES;  
        _hideesp.hidden = YES;  
    }
    return self;
}

 
- (instancetype)init {
    @throw [NSException exceptionWithName:@"Singleton"
                                   reason:@"Use +[HideFunsion sharedManager]"
                                 userInfo:nil];
    return nil;
}

 
- (void)addView:(UIView *)view
     isStreaming:(BOOL)streaming
  MenDeal:(BOOL)MenDeal {

    if (streaming) {
        [_hideesp addSubview:view];
    } else {
        [[UIApplication sharedApplication].keyWindow addSubview:view];
    }

    _hideesp.hidden = !(streaming || MenDeal);

    _hideesp.userInteractionEnabled = MenDeal || _hasInteractiveOverlay;
}

- (void)addOverlayView:(UIView *)overlay
              hostView:(UIView *)hostView
           isStreaming:(BOOL)streaming {
    if (!overlay || !hostView) return;

    if (streaming) {
        _hideesp.frame = hostView.bounds;
        _hideesp.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        if (_hideesp.superview != hostView) {
            [_hideesp removeFromSuperview];
            [hostView addSubview:_hideesp];
        }
        _hideesp.hidden = NO;
        _hasInteractiveOverlay = YES;
        _hideesp.userInteractionEnabled = YES;
        if (overlay.superview != _hideesp) [_hideesp addSubview:overlay];
        [_hideesp bringSubviewToFront:overlay];
    } else {
        _hasInteractiveOverlay = NO;
        if (overlay.superview != hostView) [hostView addSubview:overlay];
        [hostView bringSubviewToFront:overlay];
        // The overlay is now attached directly to the host view, not to the
        // protected container. The container must not intercept its touches.
        _hideesp.userInteractionEnabled = NO;
    }
}

@end
