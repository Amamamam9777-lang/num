// HMOOD__TG@i_8_f
 

 
 
 
 
  

#import "HeeeNoScreenShotView.h"

@interface HeeeNoScreenShotView ()
@property (nonatomic,strong) UITextField *textField;
@property (nonatomic,strong) UIView *clearView;

@end

@implementation HeeeNoScreenShotView

// Keep the full-screen capture-protection container visually present, but do
// not let it consume game touches outside the actual WOLF menu rectangle.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
  if (self.restrictsTouchesToInteractiveRect) {
    return CGRectContainsPoint(self.touchPassthroughInteractiveRect, point);
  }
  return [super pointInside:point withEvent:event];
}

- (instancetype)init {
  self = [super init];
  if (self) {
    [self setupUI];
  }
  return self;
}

- (instancetype)initWithFrame:(CGRect)frame {
  self = [super initWithFrame:frame];
  if (self) {
    [self setupUI];
  }
  return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
  self = [super initWithCoder:coder];
  if (self) {
    [self setupUI];
  }
  return self;
}

- (void)layoutSubviews {
  [super layoutSubviews];
  self.textField.frame = self.bounds;
  self.clearView.frame = self.bounds;
}

- (void)setupUI {
  [self addSubview:self.textField];
  self.textField.subviews.firstObject.userInteractionEnabled = YES;
  [self.textField.subviews.firstObject addSubview:self.clearView];
}

- (void)addSubview:(UIView *)view {
  // The renderer is submitted every frame. Do not move it from the secure
  // content view back and forth on every frame: that interrupts MTKView
  // presentation and can make the menu disappear while STREAM is enabled.
  if (view == self.textField || view == self.clearView) {
    [super addSubview:view];
    return;
  }

  // The secure text-field content view is the protected visual container.
  // If the view is already there, leave its hierarchy untouched.
  if (view.superview == self.clearView) {
    return;
  }

  [self.clearView addSubview:view];
}


- (UITextField *)textField {
  if (!_textField) {
    _textField = [[UITextField alloc] init];

    _textField.secureTextEntry = YES;       
  }
  
  return _textField;
}

- (UIView *)clearView {
  if (!_clearView) {
    _clearView = [[UIView alloc] init];
  }
  return _clearView;
}

@end
