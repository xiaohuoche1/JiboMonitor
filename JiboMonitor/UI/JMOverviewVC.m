#import "JMScreens.h"
#import "JMCollector.h"
#import "JMInventory.h"
#import "JMAudit.h"
#import "JMAppCell.h"
#import "JMLiquid.h"

/* ================= 概览（液态玻璃版） ================= */
@interface JMOverviewVC () {
    UIScrollView *_scroll;
    JMLiquidBackdrop *_backdrop;
    UIView *_header;
    UILabel *_heroTitle, *_heroSub;
    JMGlassView *_subPill;
    JMRingView *_ringHeat, *_ringMem, *_ringDisk;
    NSMutableArray<JMGlassView *> *_ringGlasses;
    NSMutableArray<JMStatTile *> *_tiles;
    JMGlassView *_pileCard;
    UILabel *_pileTitle, *_pileDetail;
    JMBarView *_pileBar;
    NSTimer *_timer;
    JMScanReport *_lastReport;
}
@end

@implementation JMOverviewVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"概览";
    self.view.backgroundColor = [JMTheme bg];
    [self buildBackdrop];
    [self buildUI];
    /* 先把上次的数据画出来，别让人盯着“—”等采集 */
    [self restoreCache];
    [self refresh];
    /* 以前要等 3 秒定时器才第一次采集，所以进页面先空一拍；这里立刻拉一次 */
    [self kickFetch];
}

- (void)kickFetch {
    __weak typeof(self) weakSelf = self;
    [[JMCollector shared] refreshFastAsync:^(JMCollector *c) {
        typeof(self) s = weakSelf;
        if (!s || !s.viewIfLoaded.window) return;
        [s refresh];
    }];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refresh];
    [self kickFetch];
    /* 定时器只在页面可见时存在，后台不再每 3 秒拉一次全量数据 */
    if (!_timer) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:3.0 target:self selector:@selector(tickFast) userInfo:nil repeats:YES];
        _timer.tolerance = 0.5;
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate];
    _timer = nil;
}
- (void)dealloc { [_timer invalidate]; }

- (void)buildBackdrop {
    _backdrop = [[JMLiquidBackdrop alloc] initWithFrame:CGRectZero
                                                 accent:[JMTheme accent]
                                              secondary:[JMTheme net]];
    _backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:_backdrop atIndex:0];
}

- (void)buildUI {
    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.backgroundColor = [UIColor clearColor];
    _scroll.contentInset = UIEdgeInsetsMake(0, 0, 96, 0);
    _scroll.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, 96, 0);
    [self.view addSubview:_scroll];

    /* Hero */
    _header = [UIView new];
    _header.backgroundColor = [UIColor clearColor];
    [_scroll addSubview:_header];

    _heroTitle = [UILabel new];
    _heroTitle.attributedText = [[NSAttributedString alloc] initWithString:@"季伯监控" attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy],
        NSForegroundColorAttributeName: [JMTheme text],
        NSKernAttributeName: @(0.8),
    }];
    [_header addSubview:_heroTitle];

    _subPill = [[JMGlassView alloc] initWithRadius:14 tint:[JMTheme accent]];
    [_header addSubview:_subPill];

    _heroSub = [UILabel new];
    _heroSub.text = @"正在采集…";
    _heroSub.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    _heroSub.textColor = [JMTheme sub];
    _heroSub.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [_subPill addSubview:_heroSub];

    /* 三个环，各垫一块玻璃圆盘 */
    _ringGlasses = [NSMutableArray array];
    _ringHeat = [JMRingView new];
    _ringMem = [JMRingView new];
    _ringDisk = [JMRingView new];
    for (JMRingView *r in @[_ringHeat, _ringMem, _ringDisk]) {
        JMGlassView *disc = [[JMGlassView alloc] initWithRadius:60 tint:[JMTheme accent]];
        [_header addSubview:disc];
        [_ringGlasses addObject:disc];
        [_header addSubview:r];
    }
    [_ringHeat setRingColor:[JMTheme heat]];
    [_ringMem setRingColor:[JMTheme mem]];
    [_ringDisk setRingColor:[JMTheme disk]];

    /* 指标格 */
    _tiles = [NSMutableArray array];
    NSArray *spec = @[
        @[@"CPU 负载", @"◐", [JMTheme accent]],
        @[@"真实能耗", @"⚡", [JMTheme battery]],
        @[@"网络吞吐", @"⇅", [JMTheme net]],
        @[@"电池健康", @"♥", [JMTheme danger]],
        @[@"进程数", @"▦", [JMTheme ok]],
        @[@"插件数", @"✚", [JMTheme net]],
    ];
    for (NSArray *s in spec) {
        JMStatTile *t = [JMStatTile new];
        [t configureTitle:s[0] icon:s[1] color:s[2]];
        [t enableGlassWithTint:s[2]];
        t.layer.shadowColor = [UIColor blackColor].CGColor;
        t.layer.shadowOpacity = 0.18;
        t.layer.shadowRadius = 12;
        t.layer.shadowOffset = CGSizeMake(0, 6);
        [_scroll addSubview:t];
        [_tiles addObject:t];
    }

    /* 体检卡 */
    _pileCard = [[JMGlassView alloc] initWithRadius:20 tint:[JMTheme ok]];
    [_scroll addSubview:_pileCard];

    _pileTitle = [UILabel new];
    _pileTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _pileTitle.textColor = [JMTheme text];
    [_pileCard addSubview:_pileTitle];

    _pileDetail = [UILabel new];
    _pileDetail.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
    _pileDetail.textColor = [JMTheme sub];
    _pileDetail.numberOfLines = 2;
    [_pileCard addSubview:_pileDetail];

    _pileBar = [JMBarView new];
    _pileBar.barHeight = 8;
    [_pileCard addSubview:_pileBar];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat safeTop = self.view.safeAreaInsets.top;
    _scroll.frame = self.view.bounds;
    _backdrop.frame = self.view.bounds;

    /* 自适应：390 宽为基准，窄屏等比收，大屏克制放大 */
    CGFloat s = MAX(0.90, MIN(1.10, w / 390.0));
    CGFloat side = w >= 400 ? 20.0 : 18.0;
    CGFloat y = safeTop + 10;

    _heroTitle.frame = CGRectMake(side, 4, w - side * 2, 38);

    CGSize ts = [_heroSub.text length]
        ? [_heroSub.text sizeWithAttributes:@{ NSFontAttributeName: _heroSub.font }]
        : CGSizeZero;
    CGFloat pillW = MIN(w - side * 2, MAX(96, ceil(ts.width) + 26));
    _subPill.frame = CGRectMake(side, 48, pillW, 28);
    _heroSub.frame = CGRectMake(13, 6.5, pillW - 26, 15);

    CGFloat ringS = MIN((w - side * 2 - 24) / 3.0, 118.0 * s);
    CGFloat cy = 92;
    CGFloat gap = (w - side * 2 - ringS * 3) / 2.0;
    for (NSUInteger i = 0; i < 3; i++) {
        CGFloat x = side + i * (ringS + gap);
        JMGlassView *disc = _ringGlasses[i];
        disc.frame = CGRectMake(x, cy, ringS, ringS);
        disc.glassRadius = ringS / 2.0;
        JMRingView *r = @[_ringHeat, _ringMem, _ringDisk][i];
        r.frame = CGRectMake(x, cy, ringS, ringS);
        [r layoutSubviews];
    }
    _header.frame = CGRectMake(0, y, w, cy + ringS + 16);
    y += _header.frame.size.height + 12;

    /* 指标格：≥360 双列，窄屏单列 */
    BOOL twoCol = (w >= 360);
    NSInteger cols = twoCol ? 2 : 1;
    CGFloat tileGap = 12;
    CGFloat tileW = twoCol ? (w - side * 2 - tileGap) / 2.0 : (w - side * 2);
    CGFloat tileH = twoCol ? 108.0 * s : 104.0;
    for (NSUInteger i = 0; i < _tiles.count; i++) {
        NSUInteger row = i / (NSUInteger)cols, col = i % (NSUInteger)cols;
        JMStatTile *t = _tiles[i];
        t.frame = CGRectMake(side + col * (tileW + tileGap),
                             y + row * (tileH + tileGap), tileW, tileH);
    }
    NSInteger rows = (NSInteger)((_tiles.count + (NSUInteger)cols - 1) / (NSUInteger)cols);
    y += rows * (tileH + tileGap) - tileGap + 14;

    _pileCard.frame = CGRectMake(side, y, w - side * 2, 96);
    _pileTitle.frame = CGRectMake(16, 14, w - side * 2 - 32, 18);
    _pileDetail.frame = CGRectMake(16, 36, w - side * 2 - 32, 32);
    _pileBar.frame = CGRectMake(16, 74, w - side * 2 - 32, 8);
    y += 96 + 28;

    _scroll.contentSize = CGSizeMake(w, y);
}

- (void)tickFast {
    if (!self.viewIfLoaded.window) return;
    [[JMCollector shared] refreshFastAsync:^(JMCollector *collector) { [self refresh]; }];
}

- (void)refresh {
    JMCollector *c = [JMCollector shared];
    JMSystemInfo *s = c.system;
    _heroSub.text = [NSString stringWithFormat:@"%@ · iOS %@ · %@",
                     [JMFormat modelName:s.productType],
                     s.systemVersion, [JMFormat jailbreakName:s.jailbreakType]];

    double memPct = s.mem.total ? (double)s.mem.used / s.mem.total : 0;
    double diskPct = s.disk.total ? (double)s.disk.used / s.disk.total : 0;
    double heatPct = s.thermalLevel / 100.0;

    _ringHeat.progress = heatPct;
    _ringHeat.centerTitle = [NSString stringWithFormat:@"%.0f", s.thermalLevel];
    _ringHeat.centerSub = @"热度";
    _ringHeat.ringColor = [JMTheme colorForPercent:s.thermalLevel];

    _ringMem.progress = memPct;
    _ringMem.centerTitle = [NSString stringWithFormat:@"%.0f%%", memPct * 100];
    _ringMem.centerSub = @"内存";
    _ringMem.ringColor = [JMTheme colorForPercent:memPct * 100];

    _ringDisk.progress = diskPct;
    _ringDisk.centerTitle = [NSString stringWithFormat:@"%.0f%%", diskPct * 100];
    _ringDisk.centerSub = @"存储";
    _ringDisk.ringColor = [JMTheme colorForPercent:diskPct * 100];

    /* 背景色晕跟着整机状态走：热了偏橙，内存吃满偏红，否则紫-青 */
    UIColor *second = [JMTheme net];
    if (s.thermalLevel >= 70) second = [JMTheme heat];
    else if (memPct >= 0.85) second = [JMTheme danger];
    [_backdrop setAccent:[JMTheme accent] secondary:second];

    double cpuPct = MIN(100.0, s.load1 / MAX(1, s.cpuCores) * 100.0);
    [_tiles[0] setValue:[NSString stringWithFormat:@"%.0f", cpuPct] unit:@"%"
                   note:[NSString stringWithFormat:@"负载 %.2f / %.2f", s.load1, s.load5]
               progress:cpuPct / 100.0];

    double totalE = 0;
    for (JMProcInfo *p in c.procs) totalE += p.energyJoules;
    [_tiles[1] setValue:[NSString stringWithFormat:@"%.2f", totalE] unit:@"J"
                   note:totalE > 0 ? @"内核计费累计" : @"需 root 权限读取"
               progress:MIN(1.0, totalE / 5.0)];

    uint64_t rx = s.net.wifiRxBps + s.net.wwanRxBps;
    uint64_t tx = s.net.wifiTxBps + s.net.wwanTxBps;
    [_tiles[2] setValue:[JMFormat bytesShort:rx + tx] unit:@"/s"
                   note:[NSString stringWithFormat:@"↑%@  ↓%@",
                         [JMFormat bytesShort:tx], [JMFormat bytesShort:rx]]
               progress:MIN(1.0, (rx + tx) / (2.0 * 1048576))];

    [_tiles[3] setValue:[NSString stringWithFormat:@"%.0f", s.battery.healthPercent] unit:@"%"
                   note:[NSString stringWithFormat:@"%.0f%% · %d 循环",
                         s.battery.percent, s.battery.cycleCount]
               progress:s.battery.healthPercent / 100.0];

    [_tiles[4] setValue:[NSString stringWithFormat:@"%lu", (unsigned long)s.procCount] unit:@"个"
                   note:[NSString stringWithFormat:@"运行中应用 %lu",
                         (unsigned long)[[c.apps filteredArrayUsingPredicate:
                            [NSPredicate predicateWithFormat:@"isRunning == YES"]] count]]
               progress:MIN(1.0, s.procCount / 800.0)];

    uint64_t tweakBytes = 0;
    for (JMTweakInfo *t in c.tweaks) tweakBytes += t.dylibSize;
    [_tiles[5] setValue:[NSString stringWithFormat:@"%lu", (unsigned long)s.tweakCount] unit:@"个"
                   note:[JMFormat bytesShort:tweakBytes] progress:MIN(1.0, s.tweakCount / 60.0)];

    _pileTitle.text = @"整机健康分";
    if (_lastReport) {
        _pileDetail.text = [NSString stringWithFormat:@"严重 %lu · 警告 %lu · 扫描于 %@",
                            (unsigned long)_lastReport.criticalCount,
                            (unsigned long)_lastReport.warnCount,
                            [JMFormat timeAgo:_lastReport.scannedAt]];
        _pileBar.progress = _lastReport.healthScore / 100.0;
        _pileBar.barColor = [JMTheme colorForPercent:100 - _lastReport.healthScore];
    } else {
        _pileDetail.text = @"尚未扫描。到「体检」页点一键扫描，找出异常进程与插件。";
        _pileBar.progress = 0;
        _pileBar.barColor = [JMTheme accent];
    }

    [self saveCache];
    /* 设备名 / 版本变化会让胶囊宽度变，重排一次不值几个钱 */
    [self.view setNeedsLayout];
}

#pragma mark - 冷启动缓存（先画旧数，采集回来再覆盖）

- (NSString *)cacheKey { return @"jm.overview.cache.v1"; }

- (void)saveCache {
    if (!_heroSub.text.length) return;
    NSMutableArray *rings = [NSMutableArray array];
    for (JMRingView *r in @[_ringHeat, _ringMem, _ringDisk]) {
        [rings addObject:@{ @"p": @(r.progress),
                            @"t": r.centerTitle ?: @"",
                            @"s": r.centerSub ?: @"" }];
    }
    NSMutableArray *tiles = [NSMutableArray array];
    for (JMStatTile *t in _tiles) {
        [tiles addObject:@{ @"v": t.valueLabel.text ?: @"",
                            @"u": t.unitLabel.text ?: @"",
                            @"n": t.noteLabel.text ?: @"",
                            @"p": @(t.bar.progress) }];
    }
    NSDictionary *d = @{ @"pill": _heroSub.text,
                         @"rings": rings,
                         @"tiles": tiles,
                         @"pt": _pileTitle.text ?: @"",
                         @"pd": _pileDetail.text ?: @"",
                         @"pp": @(_pileBar.progress),
                         @"ts": @([[NSDate date] timeIntervalSince1970]) };
    [[NSUserDefaults standardUserDefaults] setObject:d forKey:[self cacheKey]];
}

- (void)restoreCache {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:[self cacheKey]];
    if (!d) return;
    /* 超过一天就不拿旧数骗人了 */
    if ([[NSDate date] timeIntervalSince1970] - [d[@"ts"] doubleValue] > 86400) return;

    NSString *pill = d[@"pill"];
    if (pill.length) _heroSub.text = pill;

    NSArray *rings = d[@"rings"];
    NSArray *rv = @[_ringHeat, _ringMem, _ringDisk];
    for (NSUInteger i = 0; i < rings.count && i < rv.count; i++) {
        NSDictionary *x = rings[i];
        JMRingView *r = rv[i];
        r.progress = [x[@"p"] doubleValue];
        r.centerTitle = x[@"t"];
        r.centerSub = x[@"s"];
        r.ringColor = [JMTheme colorForPercent:r.progress * 100];
    }

    NSArray *tiles = d[@"tiles"];
    for (NSUInteger i = 0; i < tiles.count && i < _tiles.count; i++) {
        NSDictionary *x = tiles[i];
        JMStatTile *t = _tiles[i];
        t.valueLabel.text = x[@"v"];
        t.unitLabel.text = x[@"u"];
        t.noteLabel.text = x[@"n"];
        t.bar.progress = [x[@"p"] doubleValue];
    }

    _pileTitle.text = d[@"pt"];
    _pileDetail.text = d[@"pd"];
    _pileBar.progress = [d[@"pp"] doubleValue];
}
@end
