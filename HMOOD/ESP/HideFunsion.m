// HMOOD__TG@i_8_f
 

#import "HideFunsion.h"
#import "HeeeNoScreenShotView.h"

@implementation HideFunsion {
    HeeeNoScreenShotView *_hideesp;
    BOOL _hasInteractiveOverlay;
    UIView *_interactiveOverlay;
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

    // Keep native controls (especially UITextField) outside the secure-text
    // capture hierarchy. The protected container only owns hit-testing in the
    // visible overlay/menu rectangle; all other touches pass to the game.
    BOOL overlayIsInteractive = _hasInteractiveOverlay &&
        _interactiveOverlay && !_interactiveOverlay.hidden &&
        _interactiveOverlay.superview == _hideesp.superview;

    if (streaming && overlayIsInteractive) {
        _hideesp.touchPassthroughInteractiveRect =
            [_interactiveOverlay.superview convertRect:_interactiveOverlay.frame toView:_hideesp];
        _hideesp.restrictsTouchesToInteractiveRect = YES;
    } else if (streaming && MenDeal) {
        CGFloat width = view.bounds.size.width;
        CGFloat height = view.bounds.size.height;
        CGFloat scale = MIN(MIN(width * 0.98 / 1024.0,
                                height * 0.98 / 676.0), 1.20);
        CGSize menuSize = CGSizeMake(1024.0 * scale, 676.0 * scale);
        CGRect menuRectInView = CGRectMake((width - menuSize.width) * 0.5,
                                           (height - menuSize.height) * 0.5,
                                           menuSize.width,
                                           menuSize.height);
        _hideesp.touchPassthroughInteractiveRect =
            [view convertRect:menuRectInView toView:_hideesp];
        _hideesp.restrictsTouchesToInteractiveRect = YES;
    } else {
        _hideesp.restrictsTouchesToInteractiveRect = NO;
    }

    _hideesp.userInteractionEnabled = MenDeal || overlayIsInteractive;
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
        _interactiveOverlay = overlay;

        // IMPORTANT: do not put a native text field inside _hideesp's secure
        // UITextField subtree. Doing so can prevent iOS from presenting the
        // software keyboard. Keep the controls as a normal sibling above it.
        if (overlay.superview != hostView) {
            [overlay removeFromSuperview];
            [hostView addSubview:overlay];
        }
        [hostView bringSubviewToFront:overlay];

        _hideesp.touchPassthroughInteractiveRect =
            [hostView convertRect:overlay.frame toView:_hideesp];
        _hideesp.restrictsTouchesToInteractiveRect = YES;
        _hideesp.userInteractionEnabled = YES;
    } else {
        _hasInteractiveOverlay = NO;
        _interactiveOverlay = nil;
        if (overlay.superview != hostView) [hostView addSubview:overlay];
        [hostView bringSubviewToFront:overlay];
        _hideesp.restrictsTouchesToInteractiveRect = NO;
        _hideesp.userInteractionEnabled = NO;
    }
}

@end
