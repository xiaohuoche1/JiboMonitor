#import "JMLiquid.h"

static UIColor *JMLColor(NSUInteger hex, CGFloat a) {
    return [UIColor colorWithRed:((hex >> 16) & 0xff) / 255.0
                           green:((hex >> 8) & 0xff) / 255.0
                            blue:(hex & 0xff) / 255.0
                           alpha:a];
}

static CAGradientLayer *JMRadialBlob(UIColor *c) {
    CAGradientLayer *l = [CAGradientLayer layer];
    l.type = kCAGradientLayerRadial;
    l.colors = @[ (id)[c colorWithAlphaComponent:0.30].CGColor,
                  (id)[c colorWithAlphaComponent:0.09].CGColor,
                  (id)[c colorWithAlphaComponent:0.0].CGColor ];
    l.locations = @[ @0.0, @0.55, @1.0 ];
    l.startPoint = CGPointMake(0.5, 0.5);
    l.endPoint = CGPointMake(1.0, 1.0);
    return l;
}

@implementation JMGlassView {
    CAGradientLayer *_sheen;
    CALayer *_tintLayer;
    UIColor *_tintColor;
}

- (instancetype)initWithRadius:(CGFloat)radius tint:(UIColor *)tint {
    if ((self = [super initWithFrame:CGRectZero])) {
        _glassRadius = radius;
        _tintColor = tint;
        self.backgroundColor = [UIColor clearColor];
        self.layer.cornerRadius = radius;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        self.layer.borderWidth = 0.8;
        self.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.14].CGColor;

        _blurView = [[UIVisualEffectView alloc] initWithEffect:
                     [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        _blurView.userInteractionEnabled = NO;
        _blurView.layer.cornerRadius = radius;
        _blurView.layer.cornerCurve = kCACornerCurveContinuous;
        _blurView.clipsToBounds = YES;
        [self addSubview:_blurView];

        _tintLayer = [CALayer layer];
        _tintLayer.backgroundColor = [(tint ?: [UIColor whiteColor]) colorWithAlphaComponent:0.10].CGColor;
        [self.layer addSublayer:_tintLayer];

        /* 斜切高光：左上亮、右下透，玻璃的“厚度”就靠这一层 */
        _sheen = [CAGradientLayer layer];
        _sheen.colors = @[ (id)[[UIColor whiteColor] colorWithAlphaComponent:0.12].CGColor,
                           (id)[[UIColor whiteColor] colorWithAlphaComponent:0.03].CGColor,
                           (id)[[UIColor whiteColor] colorWithAlphaComponent:0.0].CGColor ];
        _sheen.locations = @[ @0.0, @0.42, @1.0 ];
        _sheen.startPoint = CGPointMake(0.0, 0.0);
        _sheen.endPoint = CGPointMake(1.0, 1.0);
        [self.layer addSublayer:_sheen];

        if (UIAccessibilityIsReduceTransparencyEnabled()) {
            _blurView.hidden = YES;
            self.backgroundColor = JMLColor(0x161C2E, 0.96);
        }
    }
    return self;
}

- (void)setGlassRadius:(CGFloat)r {
    _glassRadius = r;
    self.layer.cornerRadius = r;
    _blurView.layer.cornerRadius = r;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _blurView.frame = self.bounds;
    _tintLayer.frame = self.bounds;
    _sheen.frame = self.bounds;
}
@end

@implementation JMLiquidBackdrop {
    CAGradientLayer *_base;
    CAGradientLayer *_blobA, *_blobB, *_blobC;
}

- (instancetype)initWithFrame:(CGRect)frame accent:(UIColor *)accent secondary:(UIColor *)secondary {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = JMLColor(0x06080F, 1.0);

        _base = [CAGradientLayer layer];
        _base.colors = @[ (id)JMLColor(0x0D1428, 1.0).CGColor,
                          (id)JMLColor(0x06080F, 1.0).CGColor ];
        _base.startPoint = CGPointMake(0.1, 0.0);
        _base.endPoint = CGPointMake(0.9, 1.0);
        [self.layer addSublayer:_base];

        _blobA = JMRadialBlob(accent ?: JMLColor(0x34D3EB, 1.0));
        _blobB = JMRadialBlob(secondary ?: JMLColor(0xB48CFF, 1.0));
        _blobC = JMRadialBlob(JMLColor(0x3DDC97, 1.0));
        for (CALayer *l in @[ _blobA, _blobB, _blobC ]) [self.layer addSublayer:l];
    }
    return self;
}

- (void)setAccent:(UIColor *)accent secondary:(UIColor *)secondary {
    _blobA.colors = @[ (id)[accent colorWithAlphaComponent:0.30].CGColor,
                       (id)[accent colorWithAlphaComponent:0.09].CGColor,
                       (id)[accent colorWithAlphaComponent:0.0].CGColor ];
    _blobB.colors = @[ (id)[secondary colorWithAlphaComponent:0.26].CGColor,
                       (id)[secondary colorWithAlphaComponent:0.08].CGColor,
                       (id)[secondary colorWithAlphaComponent:0.0].CGColor ];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _base.frame = b;
    CGFloat w = b.size.width, h = b.size.height;
    CGFloat d1 = w * 1.35;
    _blobA.frame = CGRectMake(-d1 * 0.42, -d1 * 0.34, d1, d1);
    CGFloat d2 = w * 1.15;
    _blobB.frame = CGRectMake(w - d2 * 0.58, h * 0.22, d2, d2);
    CGFloat d3 = w * 1.05;
    _blobC.frame = CGRectMake(w * 0.02, h * 0.68, d3, d3);
}
@end

UIView *JMInstallBackdrop(UIView *host, UIColor *accent, UIColor *secondary) {
    JMLiquidBackdrop *bd = [[JMLiquidBackdrop alloc] initWithFrame:host.bounds
                                                            accent:accent
                                                         secondary:secondary];
    bd.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host insertSubview:bd atIndex:0];
    return bd;
}

JMGlassView *JMAddGlass(UIView *parent, CGFloat radius, UIColor * _Nullable tint) {
    JMGlassView *g = [[JMGlassView alloc] initWithRadius:radius tint:tint];
    [parent addSubview:g];
    return g;
}
