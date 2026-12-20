#import "JMAppCell.h"
#import "JMLiquid.h"
#import "JMCollector.h"
#import "JMAudit.h"

NSString *JMSortTitle(JMSortKey k) {
    switch (k) {
        case JMSortCPU:   return @"CPU";
        case JMSortMem:   return @"内存";
        case JMSortNet:   return @"流量";
        case JMSortDisk:  return @"存储";
        case JMSortHeat:  return @"发热";
        case JMSortPower: return @"耗电";
        default:          return @"名称";
    }
}
JMSortKey JMSortFromString(NSString *s) {
    if ([s isEqualToString:@"mem"])   return JMSortMem;
    if ([s isEqualToString:@"net"])   return JMSortNet;
    if ([s isEqualToString:@"disk"])  return JMSortDisk;
    if ([s isEqualToString:@"heat"])  return JMSortHeat;
    if ([s isEqualToString:@"power"]) return JMSortPower;
    if ([s isEqualToString:@"name"])  return JMSortName;
    return JMSortCPU;
}
UIColor *JMSortColor(JMSortKey k) {
    switch (k) {
        case JMSortCPU:   return [JMTheme accent];
        case JMSortMem:   return [JMTheme mem];
        case JMSortNet:   return [JMTheme net];
        case JMSortDisk:  return [JMTheme disk];
        case JMSortHeat:  return [JMTheme heat];
        case JMSortPower: return [JMTheme battery];
        default:          return [JMTheme ok];
    }
}
double JMAppMetric(JMAppInfo *a, JMSortKey k) {
    switch (k) {
        case JMSortCPU:   return a.proc.cpuPercent;
        case JMSortMem:   return (double)a.proc.memPhys;
        case JMSortNet:   return (double)a.netTotal;
        case JMSortDisk:  return (double)a.totalSize;
        case JMSortHeat:  return a.proc.heatScore;
        case JMSortPower: return a.proc.powerScore;
        default:          return 0;
    }
}
NSString *JMAppMetricText(JMAppInfo *a, JMSortKey k, NSString **unitOut, double *fracOut) {
    double f = 0;
    NSString *t = @"—", *u = @"";
    switch (k) {
        case JMSortCPU:
            t = a.isRunning ? [NSString stringWithFormat:@"%.1f", a.proc.cpuPercent] : @"0";
            u = @"%"; f = MIN(1.0, a.proc.cpuPercent / 100.0);
            break;
        case JMSortMem:
            t = a.isRunning ? [NSString stringWithFormat:@"%.0f", a.proc.memPhys / 1048576.0] : @"0";
            u = @"MB"; f = MIN(1.0, a.proc.memPhys / (1024.0 * 1024 * 1024));
            break;
        case JMSortNet:
            t = a.netKnown ? [JMFormat bytesShort:a.netTotal] : @"—";
            u = @""; f = a.netKnown ? MIN(1.0, a.netTotal / (1024.0 * 1024 * 1024)) : 0;
            break;
        case JMSortDisk:
            t = [JMFormat bytesShort:a.totalSize];
            u = @""; f = MIN(1.0, a.totalSize / (8.0 * 1024 * 1024 * 1024));
            break;
        case JMSortHeat:
            t = a.isRunning ? [NSString stringWithFormat:@"%.0f", a.proc.heatScore] : @"0";
            u = @"/100"; f = a.proc.heatScore / 100.0;
            break;
        case JMSortPower:
            t = a.isRunning ? [NSString stringWithFormat:@"%.0f", a.proc.powerScore] : @"0";
            u = @"/100"; f = a.proc.powerScore / 100.0;
            break;
        default:
            t = a.isRunning ? @"运行中" : @"未运行";
            u = @""; f = a.isRunning ? 1 : 0;
            break;
    }
    if (unitOut) *unitOut = u;
    if (fracOut) *fracOut = f;
    return t;
}

@implementation JMAppCell {
    UIImage *_iconSource;    /* 上一次绘制用到的原图 */
    UIImage *_iconRendered;  /* 已经圆角缩放好的成品 */
    BOOL _pillStyle;         /* 右侧用胶囊标签（体检页）还是大号数值（应用列表） */
    JMGlassView *_glassBack;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        /* 玻璃底：背景图占满整格，具体矩形在 layoutSubviews 里内缩，留出行间距 */
        _glassBack = [[JMGlassView alloc] initWithRadius:18 tint:nil];
        self.backgroundView = _glassBack;

        _iconView = [UIImageView new];
        _iconView.layer.cornerRadius = 11;
        _iconView.clipsToBounds = YES;
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        [self.contentView addSubview:_iconView];

        _dot = [UIView new];
        _dot.layer.cornerRadius = 3.5;
        [self.contentView addSubview:_dot];

        _badgeView = [UIImageView new];
        _badgeView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_badgeView];

        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightBold];
        _nameLabel.textColor = [JMTheme text];
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];

        _subLabel = [UILabel new];
        _subLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
        _subLabel.textColor = [JMTheme sub];
        _subLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self.contentView addSubview:_subLabel];

        _hintLabel = [UILabel new];
        _hintLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
        _hintLabel.textColor = [JMTheme sub];
        _hintLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_hintLabel];

        _metricLabel = [UILabel new];
        _metricLabel.font = [JMTheme font:17 weight:UIFontWeightBold];
        _metricLabel.textColor = [JMTheme text];
        _metricLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_metricLabel];

        _metricUnit = [UILabel new];
        _metricUnit.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightMedium];
        _metricUnit.textColor = [JMTheme sub];
        _metricUnit.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_metricUnit];

        _bar = [JMBarView new];
        _bar.barHeight = 4;
        [self.contentView addSubview:_bar];

        _rankLabel = [UILabel new];
        _rankLabel.font = [JMTheme font:10 weight:UIFontWeightBold];
        _rankLabel.textColor = [JMTheme sub];
        _rankLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_rankLabel];
    }
    return self;
}

- (void)configureWithApp:(JMAppInfo *)app sort:(JMSortKey)key rank:(NSInteger)rank {
    _badgeView.image = nil;
    _hintLabel.text = nil;
    _hintLabel.hidden = YES;
    _rankLabel.text = rank > 0 ? [NSString stringWithFormat:@"%ld", (long)rank] : @"";
    [self setIcon:app.icon fallback:app.displayName color:[JMFormat colorForKey:app.bundleId]];
    _nameLabel.text = app.displayName;
    NSMutableArray *sb = [NSMutableArray array];
    [sb addObject:app.bundleId];
    [sb addObject:app.version.length ? [@"v" stringByAppendingString:app.version] : @"v?"];
    if (app.isSystem) [sb addObject:@"系统"];
    _subLabel.text = [sb componentsJoinedByString:@" · "];

    NSString *unit = nil; double frac = 0;
    NSString *v = JMAppMetricText(app, key, &unit, &frac);
    _pillStyle = NO;
    _metricLabel.text = v;
    _metricLabel.font = [JMTheme font:17 weight:UIFontWeightBold];
    _metricLabel.textAlignment = NSTextAlignmentRight;
    _metricLabel.backgroundColor = [UIColor clearColor];
    _metricLabel.layer.cornerRadius = 0;
    _metricLabel.clipsToBounds = NO;
    _metricUnit.text = unit;
    _metricUnit.textColor = [JMTheme sub];
    UIColor *c = JMSortColor(key);
    _metricLabel.textColor = (key == JMSortCPU || key == JMSortHeat || key == JMSortPower)
        ? [JMTheme colorForPercent:frac * 100] : c;
    _bar.barColor = _metricLabel.textColor;
    _bar.progress = frac;
    _dot.backgroundColor = app.isRunning ? [JMTheme ok] : [[UIColor whiteColor] colorWithAlphaComponent:0.15];

    BOOL prot = [[JMProtector shared] isProtected:app.bundleId];
    _showsProtectBadge = prot;
    if (prot) {
        _badgeView.image = [UIImage systemImageNamed:@"lock.shield.fill"];
        _badgeView.tintColor = [JMTheme ok];
    }
    [self setNeedsLayout];
}

- (void)configureWithAnomaly:(JMAnomaly *)a {
    _badgeView.image = nil;
    _rankLabel.text = @"";
    /* 图标底色按进程名取色：以前统一用严重度色，一屏几十个红方块分不出谁是谁 */
    [self setIcon:a.icon fallback:a.title color:[JMFormat colorForKey:(a.procRole.length ? a.title : (a.bundleId ?: a.title))]];
    if (a.procRole.length) {
        /* 系统守护进程：名字后面直接跟中文角色，另起一行写清理结论 */
        _nameLabel.text = [NSString stringWithFormat:@"%@ · %@", a.title, a.procRole];
        _subLabel.text = a.detail ?: @"";
        _hintLabel.text = a.cleanHint ?: @"";
        _hintLabel.textColor = [self colorForClean:a.cleanLevel];
        _hintLabel.hidden = (_hintLabel.text.length == 0);
    } else {
        _nameLabel.text = a.title;
        _subLabel.text = [NSString stringWithFormat:@"%@ · %@", a.metricText ?: @"", a.detail ?: @""];
        _hintLabel.text = a.cleanHint ?: @"";
        _hintLabel.textColor = [self colorForClean:a.cleanLevel];
        _hintLabel.hidden = (_hintLabel.text.length == 0);
    }
    _pillStyle = YES;
    _metricLabel.text = a.severity == JMSeverityCritical ? @"严重" :
                        (a.severity == JMSeverityWarn ? @"警告" : @"提示");
    _metricLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightBold];
    _metricLabel.textAlignment = NSTextAlignmentCenter;
    _metricLabel.textColor = [self colorForSeverity:a.severity];
    _metricLabel.backgroundColor = [[self colorForSeverity:a.severity] colorWithAlphaComponent:0.16];
    _metricLabel.layer.cornerRadius = 9;
    _metricLabel.clipsToBounds = YES;
    _metricUnit.text = a.systemDaemon ? @"系统服务" : @"";
    _metricUnit.textColor = a.systemDaemon ? [self colorForClean:a.cleanLevel] : [JMTheme sub];
    _bar.barColor = _metricLabel.textColor;
    _bar.progress = a.score / 100.0;
    _dot.backgroundColor = [self colorForSeverity:a.severity];
    _badgeView.image = [UIImage systemImageNamed:(a.killable ? @"bolt.circle.fill" : @"info.circle.fill")];
    _badgeView.tintColor = _metricLabel.textColor;
    [self setNeedsLayout];
}

- (UIColor *)colorForSeverity:(JMSeverity)s {
    if (s == JMSeverityCritical) return [JMTheme danger];
    if (s == JMSeverityWarn) return [JMTheme heat];
    return [JMTheme accent];
}
- (UIColor *)colorForClean:(JMCleanLevel)l {
    switch (l) {
        case JMCleanNever:     return [JMTheme sub];
        case JMCleanCaution:   return [JMTheme battery];
        case JMCleanSafe:      return [JMTheme ok];
        default:               return [JMTheme sub];
    }
}

- (void)setIcon:(UIImage *)img fallback:(NSString *)text color:(UIColor *)c {
    /* 3 秒一次刷新会反复 configure 同一行，图标没必要重画 */
    if (img && img == _iconSource && _iconRendered) {
        _iconView.image = _iconRendered;
        return;
    }
    if (img) {
        _iconSource = img;
        _iconRendered = JMAppIconImage(img, 44, 11);
    } else {
        _iconSource = nil;
        _iconRendered = [JMFormat glyphIconForText:text color:c size:44];
    }
    _iconView.image = _iconRendered;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    _glassBack.frame = CGRectInset(self.bounds, 10, 3.5);

    CGFloat pad = 22, icon = 44, mw = 78;
    _iconView.layer.cornerRadius = 12;
    _iconView.frame = CGRectMake(pad, (b.size.height - icon) / 2, icon, icon);
    _dot.frame = CGRectMake(pad - 2, (b.size.height - 7) / 2, 7, 7);
    _dot.hidden = YES;
    CGFloat tx = pad + icon + 10;
    _rankLabel.frame = CGRectZero;
    _rankLabel.hidden = YES;

    CGFloat mid = b.size.height / 2;
    CGFloat tW = b.size.width - tx - mw - pad - 4;
    BOOL three = _hintLabel.text.length && !_hintLabel.hidden;
    if (three) {
        _nameLabel.frame = CGRectMake(tx, mid - 30, tW, 19);
        _subLabel.frame = CGRectMake(tx, mid - 9, tW, 13);
        _hintLabel.frame = CGRectMake(tx, mid + 8, b.size.width - tx - pad, 13);
        _bar.frame = CGRectMake(tx, mid + 26, MIN(140, b.size.width - tx - pad), 4);
    } else {
        _hintLabel.frame = CGRectZero;
        _nameLabel.frame = CGRectMake(tx, mid - 19, tW, 19);
        _subLabel.frame = CGRectMake(tx, mid + 2, tW, 13);
        _bar.frame = CGRectMake(tx, mid + 19, MIN(140, b.size.width - tx - pad), 4);
    }

    if (_pillStyle) {
        _metricLabel.frame = CGRectMake(b.size.width - pad - 54, mid - 25, 54, 22);
        _metricUnit.frame = CGRectMake(b.size.width - pad - 70, mid + 1, 70, 12);
    } else {
        _metricLabel.frame = CGRectMake(b.size.width - pad - mw, mid - 24, mw, 24);
        _metricUnit.frame = CGRectMake(b.size.width - pad - mw, mid + 1, mw, 12);
    }
    _badgeView.frame = _badgeView.image ? CGRectMake(b.size.width - pad - 18, 10, 15, 15) : CGRectZero;
}
@end

