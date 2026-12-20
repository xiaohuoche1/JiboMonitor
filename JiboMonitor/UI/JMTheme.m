#import "JMTheme.h"
#import "JMLiquid.h"
#import <math.h>

@implementation JMTheme
+ (UIColor *)hex:(NSUInteger)h a:(CGFloat)a {
    return [UIColor colorWithRed:((h >> 16) & 0xff) / 255.0
                           green:((h >> 8) & 0xff) / 255.0
                            blue:(h & 0xff) / 255.0 alpha:a];
}
+ (UIColor *)bg      { return [self hex:0x0B1020 a:1.0]; }
+ (UIColor *)card    { return [self hex:0x161C2E a:1.0]; }
+ (UIColor *)cardAlt { return [self hex:0x1E2538 a:1.0]; }
+ (UIColor *)text    { return [self hex:0xF2F5FF a:1.0]; }
+ (UIColor *)sub     { return [self hex:0x8C96AD a:1.0]; }
+ (UIColor *)accent  { return [self hex:0x34D3EB a:1.0]; }
+ (UIColor *)heat    { return [self hex:0xFF7A5A a:1.0]; }
+ (UIColor *)mem     { return [self hex:0x6EA8FF a:1.0]; }
+ (UIColor *)disk    { return [self hex:0x8CE284 a:1.0]; }
+ (UIColor *)net     { return [self hex:0xB48CFF a:1.0]; }
+ (UIColor *)battery { return [self hex:0xFFD166 a:1.0]; }
+ (UIColor *)danger  { return [self hex:0xFF4D6D a:1.0]; }
+ (UIColor *)ok      { return [self hex:0x3DDC97 a:1.0]; }

+ (UIColor *)colorForPercent:(double)p {
    if (p >= 85) return [self danger];
    if (p >= 70) return [self heat];
    if (p >= 45) return [self battery];
    return [self ok];
}

+ (UIFont *)font:(CGFloat)size weight:(UIFontWeight)w {
    UIFont *f = [UIFont systemFontOfSize:size weight:w];
    if (@available(iOS 13.0, *)) {
        f = [UIFont monospacedDigitSystemFontOfSize:size weight:w];
    }
    return f;
}
@end

/* ================= 环形 ================= */
@implementation JMRingView {
    CAShapeLayer *_track, *_ring;
    UILabel *_t1, *_t2;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [UIColor clearColor];
        _track = [CAShapeLayer layer];
        _track.fillColor = [UIColor clearColor].CGColor;
        _track.strokeColor = [[UIColor whiteColor] colorWithAlphaComponent:0.10].CGColor;
        _track.lineWidth = 9;
        [self.layer addSublayer:_track];

        _ring = [CAShapeLayer layer];
        _ring.fillColor = [UIColor clearColor].CGColor;
        _ring.strokeColor = [JMTheme accent].CGColor;
        _ring.lineWidth = 9;
        _ring.lineCap = kCALineCapRound;
        _ring.strokeEnd = 0;
        [self.layer addSublayer:_ring];

        _t1 = [UILabel new];
        _t1.textAlignment = NSTextAlignmentCenter;
        _t1.textColor = [JMTheme text];
        _t1.font = [JMTheme font:19 weight:UIFontWeightBold];
        [self addSubview:_t1];

        _t2 = [UILabel new];
        _t2.textAlignment = NSTextAlignmentCenter;
        _t2.textColor = [JMTheme sub];
        _t2.font = [JMTheme font:10 weight:UIFontWeightMedium];
        [self addSubview:_t2];

        _lineWidth = 9;
    }
    return self;
}
- (void)setLineWidth:(CGFloat)w { _lineWidth = w; _track.lineWidth = w; _ring.lineWidth = w; [self setNeedsLayout]; }
- (void)setProgress:(double)progress {
    _progress = MAX(0, MIN(1, progress));
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.45];
    _ring.strokeEnd = _progress;
    [CATransaction commit];
}
- (void)setRingColor:(UIColor *)c { _ringColor = c; _ring.strokeColor = c.CGColor; }
- (void)setCenterTitle:(NSString *)t { _centerTitle = [t copy]; _t1.text = t; }
- (void)setCenterSub:(NSString *)s { _centerSub = [s copy]; _t2.text = s; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGFloat inset = _lineWidth / 2 + 1;
    CGRect r = CGRectInset(b, inset, inset);
    UIBezierPath *p = [UIBezierPath bezierPathWithArcCenter:CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b))
                                                    radius:r.size.width / 2
                                                startAngle:-M_PI_2 endAngle:M_PI * 1.5 clockwise:YES];
    _track.path = p.CGPath;
    _ring.path = p.CGPath;
    CGFloat h = 18;
    _t1.frame = CGRectMake(0, CGRectGetMidY(b) - h + 1, b.size.width, h);
    _t2.frame = CGRectMake(0, CGRectGetMidY(b) + 2, b.size.width, 14);
}
@end

/* ================= 横条 ================= */
@implementation JMBarView {
    UIView *_fill;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.09];
        self.layer.cornerRadius = 3;
        self.clipsToBounds = YES;
        _fill = [UIView new];
        _fill.backgroundColor = [JMTheme accent];
        _fill.layer.cornerRadius = 3;
        [self addSubview:_fill];
        _barHeight = 6;
    }
    return self;
}
- (void)setBarHeight:(CGFloat)h {
    _barHeight = h;
    self.layer.cornerRadius = h / 2;
    _fill.layer.cornerRadius = h / 2;
    [self setNeedsLayout];
}
- (void)setProgress:(double)p { _progress = MAX(0, MIN(1, p)); [self setNeedsLayout]; }
- (void)setBarColor:(UIColor *)c { _barColor = c; _fill.backgroundColor = c; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    CGFloat w = b.size.width * _progress;
    if (_progress > 0 && w < _barHeight) w = _barHeight;
    _fill.frame = CGRectMake(0, 0, w, b.size.height);
    _fill.layer.cornerRadius = b.size.height / 2;
}
@end

/* ================= 指标小卡 ================= */
@implementation JMStatTile {
    JMGlassView *_glass;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [JMTheme card];
        self.layer.cornerRadius = 16;
        self.layer.borderWidth = 0.6;
        self.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.07].CGColor;

        _iconBox = [UIView new];
        _iconBox.layer.cornerRadius = 9;
        [self addSubview:_iconBox];

        _iconLabel = [UILabel new];
        _iconLabel.textAlignment = NSTextAlignmentCenter;
        _iconLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        [_iconBox addSubview:_iconLabel];

        _titleLabel = [UILabel new];
        _titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
        _titleLabel.textColor = [JMTheme sub];
        [self addSubview:_titleLabel];

        _valueLabel = [UILabel new];
        _valueLabel.font = [JMTheme font:22 weight:UIFontWeightBold];
        _valueLabel.textColor = [JMTheme text];
        [self addSubview:_valueLabel];

        _unitLabel = [UILabel new];
        _unitLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        _unitLabel.textColor = [JMTheme sub];
        [self addSubview:_unitLabel];

        _noteLabel = [UILabel new];
        _noteLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
        _noteLabel.textColor = [JMTheme sub];
        _noteLabel.numberOfLines = 1;
        [self addSubview:_noteLabel];

        _bar = [JMBarView new];
        _bar.barHeight = 5;
        [self addSubview:_bar];
    }
    return self;
}
- (void)enableGlassWithTint:(UIColor *)tint {
    if (_glass) return;
    _glass = [[JMGlassView alloc] initWithRadius:18 tint:tint];
    _glass.userInteractionEnabled = NO;
    _glass.frame = self.bounds;
    _glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self insertSubview:_glass atIndex:0];
    self.backgroundColor = [UIColor clearColor];
    self.layer.borderWidth = 0;
    self.layer.cornerRadius = 18;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}

- (void)configureTitle:(NSString *)t icon:(NSString *)glyph color:(UIColor *)c {
    _titleLabel.text = t;
    _iconLabel.text = glyph;
    _iconLabel.textColor = c;
    _iconBox.backgroundColor = [c colorWithAlphaComponent:0.15];
    _bar.barColor = c;
}
- (void)setValue:(NSString *)v unit:(NSString *)u note:(NSString *)n progress:(double)p {
    _valueLabel.text = v;
    _unitLabel.text = u;
    _noteLabel.text = n;
    _bar.progress = p;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    if (_glass) _glass.frame = b;
    CGFloat pad = 12;
    CGFloat w = b.size.width, h = b.size.height;

    _iconBox.frame = CGRectMake(pad, pad, 26, 26);
    _iconLabel.frame = _iconBox.bounds;
    _titleLabel.frame = CGRectMake(pad + 32, pad + 6, MAX(0, w - pad * 2 - 32), 15);

    /* 注释和进度条自下而上定位，数值框由剩余空间撑出高度。
       旧写法把数值框写死在 y=46、高 28（压到 74），注释又写死 y=h-32（96 高的卡里是 64），
       两者重叠 10pt，于是「45」被「负载 2.73 / 2.96」盖住、「9」和「30.5M」叠在一起。 */
    CGFloat barH = _bar.barHeight > 0 ? _bar.barHeight : 5;
    CGFloat noteH = 13;
    CGFloat barY = h - pad - barH;
    CGFloat noteY = barY - 4 - noteH;
    CGFloat valueY = pad + 34;
    CGFloat valueMinH = 24;
    if (noteY - 4 - valueY < valueMinH) valueY = MAX(pad + 24, noteY - 4 - valueMinH);
    CGFloat valueH = MAX(valueMinH, noteY - 4 - valueY);

    CGFloat maxW = MAX(0, w - pad * 2);
    NSString *vText = _valueLabel.text ?: @"";
    CGFloat vw = maxW;
    if (vText.length) {
        CGSize vs = [vText sizeWithAttributes:@{ NSFontAttributeName: _valueLabel.font }];
        vw = MIN(maxW, ceil(vs.width) + 1);
    }
    _valueLabel.adjustsFontSizeToFitWidth = YES;
    _valueLabel.minimumScaleFactor = 0.7;
    _valueLabel.lineBreakMode = NSLineBreakByClipping;
    _valueLabel.frame = CGRectMake(pad, valueY, vw, valueH);

    NSString *uText = _unitLabel.text ?: @"";
    _unitLabel.hidden = (uText.length == 0);
    if (uText.length) {
        [_unitLabel sizeToFit];
        CGFloat uw = MIN(40, _unitLabel.bounds.size.width);
        CGFloat ux = CGRectGetMaxX(_valueLabel.frame) + 3;
        if (ux + uw > w - pad) ux = MAX(pad, w - pad - uw);
        /* 单位贴着数值基线走，不能钻进下方注释区 */
        CGFloat uy = MIN(CGRectGetMaxY(_valueLabel.frame) - 17, noteY - 15);
        _unitLabel.frame = CGRectMake(ux, uy, uw, 14);
    }

    _noteLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _noteLabel.frame = CGRectMake(pad, noteY, maxW, noteH);
    _bar.frame = CGRectMake(pad, barY, maxW, barH);
}
@end

/* ================= 卡片 ================= */
@implementation JMCardView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [JMTheme card];
        self.layer.cornerRadius = 18;
        self.layer.borderWidth = 0.6;
        self.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.06].CGColor;

        _headerLabel = [UILabel new];
        _headerLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        _headerLabel.textColor = [JMTheme text];
        [self addSubview:_headerLabel];

        _content = [UIView new];
        [self addSubview:_content];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _headerLabel.frame = CGRectMake(16, 14, b.size.width - 32, 18);
    _content.frame = CGRectMake(0, 38, b.size.width, b.size.height - 38);
}
@end

/* ================= 格式化 ================= */
@implementation JMFormat
+ (NSString *)bytes:(uint64_t)b {
    return [NSByteCountFormatter stringFromByteCount:(long long)b countStyle:NSByteCountFormatterCountStyleFile];
}
+ (NSString *)bytesShort:(uint64_t)b {
    double v = (double)b;
    if (v >= 1073741824.0) return [NSString stringWithFormat:@"%.2fG", v / 1073741824.0];
    if (v >= 1048576.0) return [NSString stringWithFormat:@"%.1fM", v / 1048576.0];
    if (v >= 1024.0) return [NSString stringWithFormat:@"%.0fK", v / 1024.0];
    return [NSString stringWithFormat:@"%lluB", b];
}
+ (NSString *)rate:(uint64_t)bps {
    if (bps >= 1048576) return [NSString stringWithFormat:@"%.1f MB/s", bps / 1048576.0];
    if (bps >= 1024) return [NSString stringWithFormat:@"%.0f KB/s", bps / 1024.0];
    return [NSString stringWithFormat:@"%llu B/s", bps];
}
+ (NSString *)percent:(double)p { return [NSString stringWithFormat:@"%.0f%%", p]; }
+ (NSString *)duration:(NSTimeInterval)s {
    if (s < 60) return [NSString stringWithFormat:@"%.0f 秒", s];
    if (s < 3600) return [NSString stringWithFormat:@"%.0f 分钟", s / 60];
    if (s < 86400) return [NSString stringWithFormat:@"%.1f 小时", s / 3600];
    return [NSString stringWithFormat:@"%.1f 天", s / 86400];
}
+ (NSString *)timeAgo:(NSTimeInterval)ts {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSTimeInterval d = now - ts;
    if (d < 1) return @"刚刚";
    return [[self duration:d] stringByAppendingString:@"前"];
}
+ (UIColor *)colorForKey:(NSString *)key {
    if (!key.length) return [JMTheme accent];
    uint32_t h = 2166136261u;
    for (NSUInteger i = 0; i < key.length; i++) {
        h ^= (uint32_t)[key characterAtIndex:i];
        h *= 16777619u;
    }
    CGFloat hue = (h % 360) / 360.0;
    return [UIColor colorWithHue:hue saturation:0.55 brightness:0.95 alpha:1.0];
}

+ (NSString *)modelName:(NSString *)productType {
    if (!productType.length) return @"iPhone";
    static NSDictionary *map = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{
            /* iPhone 8 / X */
            @"iPhone10,1":@"iPhone 8", @"iPhone10,4":@"iPhone 8",
            @"iPhone10,2":@"iPhone 8 Plus", @"iPhone10,5":@"iPhone 8 Plus",
            @"iPhone10,3":@"iPhone X", @"iPhone10,6":@"iPhone X",
            /* XS / XR */
            @"iPhone11,2":@"iPhone XS", @"iPhone11,4":@"iPhone XS Max", @"iPhone11,6":@"iPhone XS Max",
            @"iPhone11,8":@"iPhone XR",
            /* 11 系列 */
            @"iPhone12,1":@"iPhone 11", @"iPhone12,3":@"iPhone 11 Pro", @"iPhone12,5":@"iPhone 11 Pro Max",
            @"iPhone12,8":@"iPhone SE (2nd)",
            /* 12 系列 */
            @"iPhone13,1":@"iPhone 12 mini", @"iPhone13,2":@"iPhone 12",
            @"iPhone13,3":@"iPhone 12 Pro", @"iPhone13,4":@"iPhone 12 Pro Max",
            /* 13 系列 */
            @"iPhone14,4":@"iPhone 13 mini", @"iPhone14,5":@"iPhone 13",
            @"iPhone14,2":@"iPhone 13 Pro", @"iPhone14,3":@"iPhone 13 Pro Max",
            @"iPhone14,6":@"iPhone SE (3rd)",
            /* 14 系列 */
            @"iPhone14,7":@"iPhone 14", @"iPhone14,8":@"iPhone 14 Plus",
            @"iPhone15,2":@"iPhone 14 Pro", @"iPhone15,3":@"iPhone 14 Pro Max",
            /* 15 系列 */
            @"iPhone15,4":@"iPhone 15", @"iPhone15,5":@"iPhone 15 Plus",
            @"iPhone16,1":@"iPhone 15 Pro", @"iPhone16,2":@"iPhone 15 Pro Max",
            /* 16 系列 */
            @"iPhone17,3":@"iPhone 16", @"iPhone17,4":@"iPhone 16 Plus",
            @"iPhone17,1":@"iPhone 16 Pro", @"iPhone17,2":@"iPhone 16 Pro Max",
            @"iPhone17,5":@"iPhone 16e",
            /* iPad（常用几款，其余原样显示） */
            @"iPad13,4":@"iPad Pro 11", @"iPad13,8":@"iPad Pro 12.9",
            @"iPad14,3":@"iPad Pro 11 (M2)", @"iPad14,5":@"iPad Pro 12.9 (M2)",
        };
    });
    NSString *n = map[productType];
    if (n.length) return n;
    /* 未收录：别把 iPhone18,1 这种硬件码直接怼到标题上 */
    if ([productType hasPrefix:@"iPhone"]) return @"iPhone（未收录机型）";
    if ([productType hasPrefix:@"iPad"])   return @"iPad（未收录机型）";
    if ([productType hasPrefix:@"iPod"])   return @"iPod touch";
    if ([productType hasPrefix:@"RealityDevice"]) return @"Apple Vision Pro";
    return productType;
}

+ (NSString *)jailbreakName:(NSString *)type {
    if (!type.length) return @"未知环境";
    NSString *t = [type lowercaseString];
    if ([t containsString:@"roothide"] || [t containsString:@"root hide"]) return @"隐根";
    if ([t containsString:@"rootless"]) return @"无根";
    if ([t containsString:@"rootful"])  return @"有根";
    if ([t isEqualToString:@"unknown"]) return @"未知环境";
    return type;
}
+ (UIImage *)glyphIconForText:(NSString *)text color:(UIColor *)color size:(CGFloat)size {
    static NSCache *cache; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 256; });
    CGFloat cr = 0, cg = 0, cb = 0, ca = 1;
    [color getRed:&cr green:&cg blue:&cb alpha:&ca];
    if (cr == 0 && cg == 0 && cb == 0) {
        /* 灰度色（whiteColor/blackColor）getRed 会失败，按 CGColor 分量取值，
           否则白底和黑底会撞同一个缓存键，图标颜色会串。 */
        const CGFloat *comp = CGColorGetComponents(color.CGColor);
        size_t n = CGColorGetNumberOfComponents(color.CGColor);
        if (comp && n >= 2) { cr = cg = cb = comp[0]; ca = comp[n - 1]; }
        else if (comp && n == 1) { cr = cg = cb = comp[0]; ca = 1; }
    }
    NSString *key = [NSString stringWithFormat:@"g|%@|%.1f|%.3f,%.3f,%.3f,%.3f",
                     text.length > 2 ? [text substringToIndex:2] : text, size, cr, cg, cb, ca];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size, size)
                                                     cornerRadius:size * 0.26];
    [color setFill];
    [p fill];

    /* 渐变高光 */
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGColorRef c1 = [[UIColor whiteColor] colorWithAlphaComponent:0.28].CGColor;
    CGColorRef c2 = [[UIColor whiteColor] colorWithAlphaComponent:0.02].CGColor;
    const CGFloat *comps = NULL;
    (void)comps;
    CGColorRef colors[2] = { c1, c2 };
    CFArrayRef cols = CFArrayCreate(kCFAllocatorDefault, (const void **)colors, 2,
                                    &kCFTypeArrayCallBacks);
    CGGradientRef g = CGGradientCreateWithColors(cs, cols, NULL);
    CFRelease(cols);
    CGContextSaveGState(ctx);
    [p addClip];
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0, 0), CGPointMake(size, size), 0);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);

    NSString *glyph = text.length ? [text substringToIndex:1] : @"•";
    NSDictionary *attr = @{ NSFontAttributeName: [UIFont systemFontOfSize:size * 0.55 weight:UIFontWeightHeavy],
                            NSForegroundColorAttributeName: [UIColor whiteColor] };
    CGSize gs = [glyph sizeWithAttributes:attr];
    [glyph drawAtPoint:CGPointMake((size - gs.width) / 2, (size - gs.height) / 2) withAttributes:attr];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (img) [cache setObject:img forKey:key];
    return img;
}
@end

/* 应用图标缩略：只在首次读盘时缩放一次，后续复用。
   旧版直接把 1024/180 像素原图挂在每个 JMAppInfo 上，
   上百个应用会撑出数百 MB 解码位图，滚动和界面刷新都会被内存压力拖死。 */
UIImage *JMThumbnailImage(UIImage *src, CGFloat px) {
    if (!src || px <= 0) return src;
    CGFloat scale = src.scale > 0 ? src.scale : 1.0;
    CGFloat w = src.size.width * scale, h = src.size.height * scale;
    if (w <= 0 || h <= 0) return src;
    if (w <= px && h <= px) return src;
    CGFloat f = px / MAX(w, h);
    CGSize out = CGSizeMake(MAX(1.0, floor(w * f)), MAX(1.0, floor(h * f)));
    UIGraphicsBeginImageContextWithOptions(out, NO, 1.0);
    [src drawInRect:CGRectMake(0, 0, out.width, out.height)];
    UIImage *thumb = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return thumb ?: src;
}

UIImage *JMAppIconImage(UIImage *src, CGFloat size, CGFloat radius) {
    if (!src) return nil;
    static NSCache *cache; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 512; });
    NSString *key = [NSString stringWithFormat:@"i|%p|%.1f|%.1f", (__bridge void *)src, size, radius];
    UIImage *hit = [cache objectForKey:key];
    if (hit) return hit;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0);
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size, size) cornerRadius:radius];
    [p addClip];
    [src drawInRect:CGRectMake(0, 0, size, size)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (out) [cache setObject:out forKey:key];
    return out;
}