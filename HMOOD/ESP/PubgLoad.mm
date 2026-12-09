// HMOOD__TG@i_8_f
#import "PubgLoad.h"
#import "Engine.h"
#import "menu.h"
#import "HeeeNoScreenShotView.h"
#import "HideFunsion.h"
#import "../WOLFLicense.h"
#import "obfuscate_objc.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <unistd.h>
#include <atomic>

bool aPVQRIF = false;
bool zQkX8A = false;
bool MxVsd = false;
bool MXValQy = false;
extern bool MenDeal;
extern bool hideHacker;
float menuIconAlpha = .92f;

// HMOOD__TG@i_8_f
@interface HMOODFloatingWindow : UIWindow
@property(nonatomic, weak) UIView* interactiveView;
@end

@implementation HMOODFloatingWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (UIView*)hitTest:(CGPoint)point withEvent:(UIEvent*)event {
    UIView* target = [super hitTest:point withEvent:event];
    return target && (target == self.interactiveView || [target isDescendantOfView:self.interactiveView]) ? target : nil;
}
@end

// HMOOD__TG@i_8_f
@interface ImGuiLoad () <UITextFieldDelegate, UIGestureRecognizerDelegate>
@property(nonatomic, strong) metalbiew* vna;
@property(nonatomic, strong) HMOODFloatingWindow* floatingWindow;
@property(nonatomic, strong) UIButton* menuIconView;
@property(nonatomic, strong) NSTimer* iconTimer;
@property(nonatomic, strong) UITextField* licenseTextField;
@property(nonatomic, strong) UIButton* licensePasteButton;
@property(nonatomic, strong) UIButton* licenseActivateButton;
@property(nonatomic, strong) UIView* licenseInputContainer;
@property(nonatomic, strong) UIView* licenseBackdrop;
@property(nonatomic, weak) UIView* licenseInputHostView;
@property(nonatomic, strong) UITapGestureRecognizer* licenseDismissTap;
@property(nonatomic, assign) CGPoint dragOrigin;
@property(nonatomic, assign) BOOL dragging;
@property(nonatomic, assign) CGSize previousWindowSize;
- (UIWindow*)getKeyWindow;
- (void)attachRenderer;
- (void)refreshMenuIcon;
- (void)dragMenuIcon:(UIPanGestureRecognizer*)gesture;
- (void)pasteLicenseKey:(UIButton*)sender;
- (void)activateLicenseKey:(UIButton*)sender;
@end

@implementation ImGuiLoad
+ (void)load { [self load1]; }

+ (void)load1 {
    struct kinfo_proc info;
    int query[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    size_t size = sizeof(info);
    if (sysctl(query, 4, &info, &size, NULL, 0) == 0 && (info.kp_proc.p_flag & P_TRACED)) {
        abort();
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [[self share] initTapGes];
    });
}

+ (instancetype)share {
    static ImGuiLoad* instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[ImGuiLoad alloc] init]; });
    return instance;
}

- (UIWindow*)getKeyWindow {
    UIWindow* fallback = nil;
    for (UIScene* scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive)
            continue;
        for (UIWindow* window in ((UIWindowScene*)scene).windows) {
            if (window == self.floatingWindow || [window isKindOfClass:HMOODFloatingWindow.class] ||
                window.hidden || window.windowLevel != UIWindowLevelNormal) continue;
            if (window.isKeyWindow) return window;
            if (!fallback && window.rootViewController) fallback = window;
        }
    }
    return fallback;
}

- (void)attachRenderer {
    UIWindow* window = [self getKeyWindow];
    if (!window || !window.rootViewController) return;
    if (!self.vna) self.vna = [[metalbiew alloc] init];
    UIView* view = self.vna.view;
    view.frame = window.bounds;
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (!view.superview) [window.rootViewController.view addSubview:view];
    // Keep Metal from swallowing taps intended for the native license overlay.
    view.userInteractionEnabled = WOLFLicenseIsReady() && MenDeal;
}

- (void)initTapGes {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self initTapGes]; });
        return;
    }
    [self attachRenderer];
    [self refreshMenuIcon];
    if (!self.iconTimer) {
        __weak ImGuiLoad* weakSelf = self;
        self.iconTimer = [NSTimer timerWithTimeInterval:.25 repeats:YES block:^(NSTimer* timer) {
            (void)timer;
            [weakSelf refreshMenuIcon];
        }];
        [NSRunLoop.mainRunLoop addTimer:self.iconTimer forMode:NSRunLoopCommonModes];
    }
}

- (void)refreshMenuIcon {
    UIWindow* window = [self getKeyWindow];
    if (!window) { self.floatingWindow.hidden = YES; return; }
    if (!WOLFLicenseIsReady()) { self.floatingWindow.hidden = YES; [self setLicenseInputVisible:YES]; return; }
    [self setLicenseInputVisible:NO];
    if (!self.floatingWindow || self.floatingWindow.windowScene != window.windowScene) {
        self.floatingWindow.hidden = YES;
        HMOODFloatingWindow* floating = [[HMOODFloatingWindow alloc] initWithWindowScene:window.windowScene];
        floating.frame = window.bounds;
        floating.backgroundColor = UIColor.clearColor;
        floating.windowLevel = UIWindowLevelAlert + 1.f;
        UIViewController* controller = [UIViewController new];
        controller.view = [[HeeeNoScreenShotView alloc] initWithFrame:floating.bounds];
        controller.view.backgroundColor = UIColor.clearColor;
        floating.rootViewController = controller;
        UIButton* icon = [UIButton buttonWithType:UIButtonTypeCustom];
        icon.frame = CGRectMake(0, 0, 52, 52);
        icon.adjustsImageWhenHighlighted = NO;
        UIImage* image = GetMenuBadgeImage();
        if (image) [icon setImage:image forState:UIControlStateNormal];
        else {
            [icon setTitle:@"H" forState:UIControlStateNormal];
            [icon setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            icon.backgroundColor = [UIColor colorWithRed:.35f green:.02f blue:.08f alpha:1.f];
        }
        icon.imageView.contentMode = UIViewContentModeScaleAspectFill;

// Круглая кнопка
icon.layer.cornerRadius = 26.f;
icon.layer.masksToBounds = YES;
icon.clipsToBounds = YES;

// Круглая обрезка самого изображения
icon.imageView.layer.cornerRadius = 26.f;
icon.imageView.layer.masksToBounds = YES;
icon.imageView.clipsToBounds = YES;

icon.accessibilityLabel = WOLF_UI_STRING("HMOOD VIP");
        icon.layer.shadowColor = UIColor.blackColor.CGColor;
        icon.layer.shadowOpacity = .5f;
        icon.layer.shadowRadius = 4.f;
        icon.layer.shadowOffset = CGSizeMake(0, 2);
        [icon addTarget:self action:@selector(show) forControlEvents:UIControlEventTouchUpInside];
        UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragMenuIcon:)];
        pan.cancelsTouchesInView = YES;
        [icon addGestureRecognizer:pan];
        [controller.view addSubview:icon];
        floating.interactiveView = icon;
        self.floatingWindow = floating;
        self.menuIconView = icon;
        self.previousWindowSize = floating.bounds.size;
        NSUserDefaults* defaults = NSUserDefaults.standardUserDefaults;
        const CGFloat x = [defaults objectForKey:@"HMOODIconX"] ? [defaults doubleForKey:@"HMOODIconX"] : .94;
        const CGFloat y = [defaults objectForKey:@"HMOODIconY"] ? [defaults doubleForKey:@"HMOODIconY"] : .32;
        icon.center = CGPointMake(x * floating.bounds.size.width, y * floating.bounds.size.height);
    }
    [self attachRenderer];
    self.floatingWindow.frame = window.bounds;
    const CGSize previous = self.previousWindowSize, current = self.floatingWindow.bounds.size;
    if (!self.dragging && previous.width > 0 && previous.height > 0 && !CGSizeEqualToSize(previous, current))
        self.menuIconView.center = CGPointMake(self.menuIconView.center.x * current.width / previous.width,
                                               self.menuIconView.center.y * current.height / previous.height);
    self.previousWindowSize = current;
    if (!self.dragging) {
        CGPoint center = self.menuIconView.center;
        const UIEdgeInsets safe = window.safeAreaInsets;
        center.x = fmax(safe.left + 29.f, fmin(self.floatingWindow.bounds.size.width - safe.right - 29.f, center.x));
        center.y = fmax(safe.top + 29.f, fmin(self.floatingWindow.bounds.size.height - safe.bottom - 29.f, center.y));
        self.menuIconView.center = center;
    }
    self.menuIconView.alpha = MenDeal ? 1.f : menuIconAlpha;
    self.floatingWindow.hidden = NO;
}

- (void)setLicenseInputVisible:(BOOL)visible {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self setLicenseInputVisible:visible]; });
        return;
    }

    [self attachRenderer];
    UIWindow *window = [self getKeyWindow];
    UIView *host = window.rootViewController.view;
    if (!host) return;

    // Keep the native controls above the Metal renderer. A UITextField placed
    // inside MTKView can lose hit-testing when the renderer changes interaction state.
    if (!self.licenseInputContainer || self.licenseInputHostView != host) {
        [self.licenseInputContainer removeFromSuperview];
        [self.licenseBackdrop removeFromSuperview];

        UIView *backdrop = [[UIView alloc] initWithFrame:host.bounds];
        backdrop.backgroundColor = UIColor.blackColor;
        backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        backdrop.userInteractionEnabled = NO;
        [host addSubview:backdrop];
        self.licenseBackdrop = backdrop;

        UIView *container = [[UIView alloc] initWithFrame:CGRectZero];
        // Compact dark card behind the native license controls.
        container.backgroundColor = UIColor.blackColor;
        container.layer.cornerRadius = 14.0;
        container.layer.borderWidth = 1.0;
        container.layer.borderColor = [UIColor colorWithWhite:0.28 alpha:1.0].CGColor;
        container.layer.shadowColor = UIColor.blackColor.CGColor;
        container.layer.shadowOpacity = 0.32;
        container.layer.shadowRadius = 12.0;
        container.layer.shadowOffset = CGSizeMake(0, 5);
        container.userInteractionEnabled = YES;
        container.clipsToBounds = NO;

        UITextField *field = [[UITextField alloc] initWithFrame:CGRectZero];
        field.borderStyle = UITextBorderStyleNone;
        field.backgroundColor = UIColor.whiteColor;
        field.layer.cornerRadius = 8.0;
        field.layer.borderWidth = 1.0;
        field.layer.borderColor = [UIColor colorWithWhite:0.82 alpha:1.0].CGColor;
        field.textColor = UIColor.blackColor;
        field.tintColor = [UIColor colorWithRed:.75 green:.08 blue:.16 alpha:1.0];
        field.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
        field.placeholder = WOLF_UI_STRING("Enter WOLF license key");
        field.keyboardAppearance = UIKeyboardAppearanceLight;
        field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:field.placeholder attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.45 alpha:1.0]}];
        field.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.spellCheckingType = UITextSpellCheckingTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.returnKeyType = UIReturnKeyDone;
        field.delegate = self;
        field.keyboardType = UIKeyboardTypeASCIICapable;
        field.autoresizingMask = UIViewAutoresizingNone;
        field.userInteractionEnabled = YES;
        field.enabled = YES;
        field.text = @"";
        [field addTarget:self action:@selector(focusLicenseField:) forControlEvents:UIControlEventTouchDown];

        UIButton *paste = [UIButton buttonWithType:UIButtonTypeSystem];
        paste.backgroundColor = [UIColor colorWithRed:.72 green:.05 blue:.13 alpha:1];
        // Compact circular paste control beside the license field.
        paste.layer.cornerRadius = 24.0;
        paste.layer.masksToBounds = YES;
        paste.clipsToBounds = YES;
        paste.layer.borderWidth = 1.0;
        paste.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
        [paste setTitle:@"↓" forState:UIControlStateNormal];
        [paste setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        paste.titleLabel.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
        paste.accessibilityLabel = WOLF_UI_STRING("Paste license key from clipboard");
        [paste addTarget:self action:@selector(pasteLicenseKey:) forControlEvents:UIControlEventTouchUpInside];

        UIButton *activate = [UIButton buttonWithType:UIButtonTypeSystem];
        activate.backgroundColor = UIColor.blackColor;
        activate.layer.borderWidth = 1.0;
        activate.layer.borderColor = [UIColor colorWithWhite:0.30 alpha:1.0].CGColor;
        activate.layer.cornerRadius = 9.0;
        activate.layer.masksToBounds = YES;
        [activate setTitle:WOLF_UI_STRING("ACTIVATE LICENSE") forState:UIControlStateNormal];
        [activate setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        activate.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        [activate addTarget:self action:@selector(activateLicenseKey:) forControlEvents:UIControlEventTouchUpInside];

        [container addSubview:field];
        [container addSubview:paste];
        [container addSubview:activate];
        [host addSubview:container];

        self.licenseInputContainer = container;
        self.licenseTextField = field;
        self.licensePasteButton = paste;
        self.licenseActivateButton = activate;
        self.licenseInputHostView = host;
    }

    CGFloat totalWidth = MIN(390.0, MAX(260.0, host.bounds.size.width - 32.0));
    CGFloat pasteWidth = 48.0;
    CGFloat gap = 10.0;
    CGFloat fieldWidth = totalWidth - pasteWidth - gap;
    CGFloat rowHeight = 48.0;
    CGFloat height = 104.0;
    CGFloat x = (host.bounds.size.width - totalWidth) * 0.5;
    CGFloat y = host.bounds.size.height * 0.5 - height * 0.5;

    self.licenseInputContainer.frame = CGRectMake(x, y, totalWidth, height);
    self.licenseTextField.frame = CGRectMake(0, 0, fieldWidth, rowHeight);
    self.licensePasteButton.frame = CGRectMake(fieldWidth + gap, 0, pasteWidth, rowHeight);
    self.licenseActivateButton.frame = CGRectMake(0, rowHeight + 8.0, totalWidth, 48.0);
    self.licenseInputContainer.hidden = !visible;
    self.licenseBackdrop.hidden = !visible;

    if (visible) {
        [host bringSubviewToFront:self.licenseBackdrop];
        [host bringSubviewToFront:self.licenseInputContainer];
        // Tapping anywhere outside the text field/buttons dismisses the keyboard.
        if (!self.licenseDismissTap || self.licenseDismissTap.view != host) {
            [self.licenseDismissTap.view removeGestureRecognizer:self.licenseDismissTap];
            self.licenseDismissTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissLicenseKeyboard:)];
            self.licenseDismissTap.cancelsTouchesInView = NO;
            self.licenseDismissTap.delegate = self;
            [host addGestureRecognizer:self.licenseDismissTap];
        }
        // Route the license card through the same screen-capture protection
        // container as the renderer while STREAM is enabled.
        [[HideFunsion sharedManager] addOverlayView:self.licenseInputContainer
                                           hostView:host
                                        isStreaming:hideHacker];
        self.licenseInputContainer.userInteractionEnabled = YES;
        self.licenseTextField.userInteractionEnabled = YES;
        self.licenseTextField.enabled = YES;
    } else if (self.licenseTextField.isFirstResponder) {
        [self.licenseTextField resignFirstResponder];
    }
}

- (void)dismissLicenseKeyboard:(UITapGestureRecognizer *)gesture {
    (void)gesture;
    if (self.licenseTextField.isFirstResponder) {
        [self.licenseTextField resignFirstResponder];
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.licenseDismissTap) {
        // Do not steal taps from the text field or either license button.
        UIView *view = touch.view;
        while (view && view != self.licenseInputHostView) {
            if ([view isKindOfClass:UIControl.class]) return NO;
            view = view.superview;
        }
    }
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    (void)textField;
    [self.licenseTextField resignFirstResponder];
    return YES;
}

- (void)focusLicenseField:(UITextField *)sender {
    // Explicitly request the iOS keyboard when the user taps the field.
    dispatch_async(dispatch_get_main_queue(), ^{
        [sender becomeFirstResponder];
    });
}

- (void)pasteLicenseKey:(UIButton *)sender {
    (void)sender;
    NSString *clipboard = UIPasteboard.generalPasteboard.string;
    if (clipboard.length > 0) {
        self.licenseTextField.text = [clipboard stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    [self.licenseTextField becomeFirstResponder];
}

- (void)activateLicenseKey:(UIButton *)sender {
    (void)sender;
    NSString *key = [self.licenseTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (key.length == 0) return;
    [self.licenseTextField resignFirstResponder];
    WOLFLicenseSubmit(key.UTF8String);
}

- (NSString *)licenseInputText { return self.licenseTextField.text ?: @""; }

- (void)dragMenuIcon:(UIPanGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.dragging = YES;
        self.dragOrigin = self.menuIconView.center;
    }
    const CGPoint shift = [gesture translationInView:self.floatingWindow.rootViewController.view];
    if (gesture.state == UIGestureRecognizerStateChanged)
        self.menuIconView.center = CGPointMake(self.dragOrigin.x + shift.x, self.dragOrigin.y + shift.y);
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        self.dragging = NO;
        [self refreshMenuIcon];
        const CGSize size = self.floatingWindow.bounds.size;
        if (size.width > 0 && size.height > 0) {
            [NSUserDefaults.standardUserDefaults setDouble:self.menuIconView.center.x / size.width forKey:@"HMOODIconX"];
            [NSUserDefaults.standardUserDefaults setDouble:self.menuIconView.center.y / size.height forKey:@"HMOODIconY"];
        }
    }
}

- (void)updateMenuIconAlpha:(float)alpha {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self updateMenuIconAlpha:alpha]; });
        return;
    }
    menuIconAlpha = fmaxf(.35f, fminf(1.f, alpha));
    [self refreshMenuIcon];
}

- (void)show {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self show]; });
        return;
    }
    [self attachRenderer];
    if (!self.vna.view.superview) return;
    MenDeal = !MenDeal;
    self.vna.view.userInteractionEnabled = MenDeal;
    [self refreshMenuIcon];
}
@end

static std::atomic<int> gWolfLicenseFieldVisibility(-1);
void WOLFSetLicenseInputVisible(BOOL visible) {
    const int desired = visible ? 1 : 0;
    if (gWolfLicenseFieldVisibility.exchange(desired) == desired) return;
    if ([NSThread isMainThread]) [[ImGuiLoad share] setLicenseInputVisible:visible];
    else dispatch_async(dispatch_get_main_queue(), ^{ [[ImGuiLoad share] setLicenseInputVisible:visible]; });
}
NSString *WOLFGetLicenseInputText(void) { return [[ImGuiLoad share] licenseInputText]; }
