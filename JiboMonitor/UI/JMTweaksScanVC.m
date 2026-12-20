#import "JMScreens.h"
#import "JMCollector.h"
#import "JMInventory.h"
#import "JMAudit.h"
#import "JMAppCell.h"
#import "JMLiquid.h"

#pragma mark - 插件 Cell
@interface JMTweakCell : UITableViewCell {
    JMGlassView *_glassBack;
}
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, strong) UILabel *sizeLabel;
@property (nonatomic, strong) UILabel *sizeUnit;
@property (nonatomic, strong) UILabel *filterLabel;
- (void)configure:(JMTweakInfo *)t;
@end

@implementation JMTweakCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)ri {
    if ((self = [super initWithStyle:style reuseIdentifier:ri])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _glassBack = [[JMGlassView alloc] initWithRadius:18 tint:nil];
        self.backgroundView = _glassBack;

        _iconView = [UIImageView new];
        _iconView.layer.cornerRadius = 11;
        _iconView.clipsToBounds = YES;
        [self.contentView addSubview:_iconView];

        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        _nameLabel.textColor = [JMTheme text];
        [self.contentView addSubview:_nameLabel];

        _subLabel = [UILabel new];
        _subLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
        _subLabel.textColor = [JMTheme sub];
        [self.contentView addSubview:_subLabel];

        _filterLabel = [UILabel new];
        _filterLabel.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightMedium];
        _filterLabel.textColor = [JMTheme net];
        _filterLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_filterLabel];

        _sizeLabel = [UILabel new];
        _sizeLabel.font = [JMTheme font:16 weight:UIFontWeightBold];
        _sizeLabel.textColor = [JMTheme disk];
        _sizeLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_sizeLabel];

        _sizeUnit = [UILabel new];
        _sizeUnit.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightMedium];
        _sizeUnit.textColor = [JMTheme sub];
        _sizeUnit.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_sizeUnit];
    }
    return self;
}
- (void)configure:(JMTweakInfo *)t {
    if (t.icon) _iconView.image = JMAppIconImage(t.icon, 44, 11);
    else _iconView.image = [JMFormat glyphIconForText:t.name color:[JMFormat colorForKey:t.packageId] size:44];
    _nameLabel.text = t.name;
    _subLabel.text = [NSString stringWithFormat:@"%@ · v%@ · %@",
                      t.packageId, t.version.length ? t.version : @"?",
                      t.author.length ? t.author : @"未知作者"];
    _filterLabel.text = t.filterDesc.length
        ? [NSString stringWithFormat:@"注入 %lu 个应用", (unsigned long)[t.filterDesc componentsSeparatedByString:@", "].count]
        : (t.section.length ? t.section : @"");
    _sizeLabel.text = [JMFormat bytesShort:t.dylibSize];
    _sizeUnit.text = @"dylib";
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    _glassBack.frame = CGRectInset(self.bounds, 10, 3.5);
    CGFloat pad = 22;
    _iconView.frame = CGRectMake(pad, (b.size.height - 44) / 2, 44, 44);
    _iconView.layer.cornerRadius = 12;
    CGFloat tx = pad + 44 + 10;
    CGFloat rx = b.size.width - pad - 72;
    _nameLabel.frame = CGRectMake(tx, 11, rx - tx - 4, 19);
    _subLabel.frame = CGRectMake(tx, 31, rx - tx - 4, 13);
    _filterLabel.frame = CGRectMake(tx, 46, rx - tx - 4, 12);
    _sizeLabel.frame = CGRectMake(b.size.width - pad - 72, 15, 72, 21);
    _sizeUnit.frame = CGRectMake(b.size.width - pad - 72, 37, 72, 12);
}
@end

/* ================= 插件列表 ================= */
@interface JMTweaksVC () <UITableViewDataSource, UITableViewDelegate> {
    UITableView *_tv;
    NSArray<JMTweakInfo *> *_data;
    UIView *_summary;
    UILabel *_sumTitle, *_sumSub;
    JMBarView *_sumBar;
    UISegmentedControl *_seg;
    UILabel *_heroLabel;
    UIView *_pillBox;
    UILabel *_pillLabel;
    UILabel *_statNum[3];
    UILabel *_statKey[3];
}
@end

@implementation JMTweaksVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"插件";
    self.view.backgroundColor = [JMTheme bg];
    JMInstallBackdrop(self.view, [JMTheme net], [JMTheme accent]);

    _heroLabel = [UILabel new];
    _heroLabel.text = @"已装插件";
    _heroLabel.font = [JMTheme font:26 weight:UIFontWeightHeavy];
    _heroLabel.textColor = [JMTheme text];
    [self.view addSubview:_heroLabel];

    _pillBox = [UIView new];
    _pillBox.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.07];
    _pillBox.layer.cornerRadius = 12;
    _pillBox.layer.borderWidth = 0.7;
    _pillBox.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.12].CGColor;
    [self.view addSubview:_pillBox];

    _pillLabel = [UILabel new];
    _pillLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    _pillLabel.textColor = [JMTheme sub];
    _pillLabel.textAlignment = NSTextAlignmentCenter;
    [_pillBox addSubview:_pillLabel];

    _summary = JMAddGlass(self.view, 20, nil);
    for (int i = 0; i < 3; i++) {
        _statNum[i] = [UILabel new];
        _statNum[i].font = [JMTheme font:19 weight:UIFontWeightBold];
        _statNum[i].textColor = [JMTheme text];
        [_summary addSubview:_statNum[i]];
        _statKey[i] = [UILabel new];
        _statKey[i].font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightMedium];
        _statKey[i].textColor = [JMTheme sub];
        [_summary addSubview:_statKey[i]];
    }

    _sumTitle = [UILabel new];
    _sumTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    _sumTitle.textColor = [JMTheme text];
    [_summary addSubview:_sumTitle];

    _sumSub = [UILabel new];
    _sumSub.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    _sumSub.textColor = [JMTheme sub];
    _sumSub.numberOfLines = 2;
    [_summary addSubview:_sumSub];

    _sumBar = [JMBarView new];
    _sumBar.barHeight = 8;
    [_summary addSubview:_sumBar];

    _tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tv.backgroundColor = [UIColor clearColor];
    _tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tv.rowHeight = 78;
    _tv.dataSource = self;
    _tv.delegate = self;
    [_tv registerClass:[JMTweakCell class] forCellReuseIdentifier:@"tweak"];
    [self.view addSubview:_tv];

    [[JMCollector shared] refreshAllAsync:^(JMCollector *collector) {
        if (self.viewIfLoaded.window) [self reload];
    }];
    [self reload];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat y = self.view.safeAreaInsets.top + 2;
    _heroLabel.frame = CGRectMake(22, y, w - 44, 34);
    _heroLabel.font = [JMTheme font:(w >= 400 ? 27 : 26) weight:UIFontWeightHeavy];
    CGFloat pw = MIN(w - 44, [_pillLabel sizeThatFits:CGSizeMake(w - 80, 24)].width + 26);
    _pillBox.frame = CGRectMake(22, y + 40, pw, 24);
    _pillLabel.frame = CGRectMake(13, 0, pw - 26, 24);
    y += 40 + 24 + 12;

    _summary.frame = CGRectMake(14, y, w - 28, 74);
    CGFloat colW = (w - 28) / 3.0;
    for (int i = 0; i < 3; i++) {
        _statNum[i].frame = CGRectMake(14 + i * colW + 12, 14, colW - 20, 24);
        _statKey[i].frame = CGRectMake(14 + i * colW + 12, 41, colW - 20, 14);
    }
    _sumBar.hidden = YES;
    y += 74 + 10;
    _tv.frame = CGRectMake(0, y, w, self.view.bounds.size.height - y);
}

- (void)reload {
    _data = [JMCollector shared].tweaks;
    uint64_t total = 0;
    for (JMTweakInfo *t in _data) total += t.dylibSize;
    uint64_t maxSize = 0;
    for (JMTweakInfo *t in _data) maxSize = MAX(maxSize, t.dylibSize);
    _statNum[0].text = [NSString stringWithFormat:@"%lu", (unsigned long)_data.count];
    _statKey[0].text = @"插件数";
    _statNum[1].text = [JMFormat bytesShort:total];
    _statKey[1].text = @"dylib 合计";
    _statNum[2].text = [JMFormat bytesShort:maxSize];
    _statKey[2].text = @"最大单包";
    _pillLabel.text = [NSString stringWithFormat:@"%lu 个 · 合计 %@ · 点开看注入目标",
                       (unsigned long)_data.count, [JMFormat bytesShort:total]];
    _sumTitle.text = nil;
    _sumSub.text = nil;
    [_tv reloadData];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _data.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    JMTweakCell *c = [t dequeueReusableCellWithIdentifier:@"tweak" forIndexPath:ip];
    [c configure:_data[ip.row]];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    JMTweakInfo *tw = _data[ip.row];
    UIAlertController *al = [UIAlertController alertControllerWithTitle:tw.name
        message:[NSString stringWithFormat:
            @"包名：%@\n版本：%@\n作者：%@\n分区：%@\n安装体积：%@\ndylib：%@\n路径：%@\n注入目标：%@\n\n%@",
            tw.packageId, tw.version, tw.author, tw.section,
            [JMFormat bytes:tw.installedSize], [JMFormat bytes:tw.dylibSize],
            tw.dylibPath ?: @"—",
            tw.filterDesc.length ? tw.filterDesc : @"全局",
            tw.desc.length ? tw.desc : @"（无描述）"]
        preferredStyle:UIAlertControllerStyleAlert];
    [al addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:al animated:YES completion:nil];
}
@end

/* ================= 一键扫描 / 异常 ================= */
@interface JMScanVC () <UITableViewDataSource, UITableViewDelegate> {
    UIScrollView *_scroll;
    UIView *_hero;
    JMRingView *_ring;
    UILabel *_heroTitle, *_heroSub, *_heroHint;
    UIButton *_scanBtn;
    UISegmentedControl *_seg;
    UITableView *_tv;
    NSArray<JMAnomaly *> *_filtered;
    JMScanReport *_report;
    BOOL _scanning;
    UIProgressView *_prog;
    UILabel *_progLabel;
    NSUInteger _matchedCount;
    JMGlassView *_segGlass;
}
@end

@implementation JMScanVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"体检";
    self.view.backgroundColor = [JMTheme bg];
    JMInstallBackdrop(self.view, [JMTheme danger], [JMTheme net]);

    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];

    _hero = JMAddGlass(_scroll, 22, nil);

    _ring = [JMRingView new];
    _ring.lineWidth = 11;
    _ring.ringColor = [JMTheme ok];
    _ring.centerTitle = @"—";
    _ring.centerSub = @"健康分";
    [_hero addSubview:_ring];

    _heroTitle = [UILabel new];
    _heroTitle.text = @"未扫描";
    _heroTitle.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    _heroTitle.textColor = [JMTheme text];
    [_hero addSubview:_heroTitle];

    _heroSub = [UILabel new];
    _heroSub.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
    _heroSub.textColor = [JMTheme sub];
    _heroSub.numberOfLines = 3;
    _heroSub.text = @"点下面的一键扫描，遍历全部进程、应用与插件，\n找出高 CPU、内存泄漏、异常耗电、\n残留 dylib 等问题。";
    [_hero addSubview:_heroSub];

    _scanBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_scanBtn setTitle:@"一键扫描" forState:UIControlStateNormal];
    [_scanBtn setTitleColor:[JMTheme accent] forState:UIControlStateNormal];
    _scanBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    _scanBtn.backgroundColor = [[JMTheme accent] colorWithAlphaComponent:0.12];
    _scanBtn.layer.cornerRadius = 22;
    _scanBtn.layer.borderWidth = 0.9;
    _scanBtn.layer.borderColor = [[JMTheme accent] colorWithAlphaComponent:0.55].CGColor;
    [_scanBtn addTarget:self action:@selector(doScan) forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:_scanBtn];

    _prog = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    _prog.progressTintColor = [JMTheme accent];
    _prog.trackTintColor = [JMTheme cardAlt];
    _prog.hidden = YES;
    [_scroll addSubview:_prog];

    _progLabel = [UILabel new];
    _progLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightMedium];
    _progLabel.textColor = [JMTheme sub];
    _progLabel.hidden = YES;
    [_scroll addSubview:_progLabel];

    _seg = [[UISegmentedControl alloc] initWithItems:@[@"全部", @"严重", @"警告", @"提示", @"可清理"]];
    _seg.selectedSegmentIndex = 0;
    if (@available(iOS 13.0, *)) _seg.selectedSegmentTintColor = [[UIColor whiteColor] colorWithAlphaComponent:0.16];
    _seg.backgroundColor = [UIColor clearColor];
    [_seg setTitleTextAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightMedium],
                                    NSForegroundColorAttributeName: [JMTheme sub] }
                        forState:UIControlStateNormal];
    [_seg setTitleTextAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold],
                                    NSForegroundColorAttributeName: [UIColor blackColor] }
                        forState:UIControlStateSelected];
    [_seg addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventValueChanged];
    _segGlass = JMAddGlass(_scroll, 17, nil);
    [_segGlass addSubview:_seg];

    _tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tv.backgroundColor = [UIColor clearColor];
    _tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tv.rowHeight = 96;
    _tv.dataSource = self;
    _tv.delegate = self;
    _tv.scrollEnabled = NO;
    [_tv registerClass:[JMAppCell class] forCellReuseIdentifier:@"ano"];
    [_scroll addSubview:_tv];

    _heroHint = [UILabel new];
    _heroHint.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
    _heroHint.textColor = [JMTheme sub];
    _heroHint.numberOfLines = 3;
    _heroHint.text = @"左滑可结束第三方进程；标「系统」的是系统服务，只做说明、不能结束。";
    [_scroll addSubview:_heroHint];

    [self reload];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    _scroll.frame = self.view.bounds;
    CGFloat y = self.view.safeAreaInsets.top + 8;

    _hero.frame = CGRectMake(14, y, w - 28, 150);
    _ring.frame = CGRectMake(16, 25, 100, 100);
    [_ring layoutSubviews];
    _heroTitle.frame = CGRectMake(132, 28, w - 28 - 152, 22);
    _heroSub.frame = CGRectMake(132, 52, w - 28 - 152, 62);
    y += 150 + 10;

    _scanBtn.frame = CGRectMake(14, y, w - 28, 46);
    y += 46 + 8;
    BOOL scanning = _scanning;
    _prog.hidden = !scanning;
    _progLabel.hidden = !scanning;
    _prog.frame = CGRectMake(20, y, w - 40, 3);
    _progLabel.frame = CGRectMake(20, y + 5, w - 40, 14);
    y += scanning ? 24 : 6;
    _segGlass.frame = CGRectMake(14, y, w - 28, 38);
    _seg.frame = CGRectMake(3, 3, w - 34, 32);
    y += 38 + 8;

    _tv.frame = CGRectMake(0, y, w, MAX(1, _filtered.count) * 96);
    y += _tv.frame.size.height + 8;
    _heroHint.frame = CGRectMake(18, y, w - 36, 34);
    y += 40;
    _scroll.contentSize = CGSizeMake(w, y);
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self viewDidLayoutSubviews]; }

- (void)doScan {
    if (_scanning) return;
    _scanning = YES;
    [_scanBtn setTitle:@"扫描中…" forState:UIControlStateNormal];
    _scanBtn.enabled = NO;
    _prog.hidden = NO; _progLabel.hidden = NO;
    _prog.progress = 0;

    __weak typeof(self) weakSelf = self;
    [[JMCollector shared] scanAsyncWithProgress:^(NSString *stage, double progress) {
        typeof(self) s = weakSelf;
        if (!s) return;
        s->_progLabel.text = stage ?: @"扫描中…";
        [s->_prog setProgress:(float)MAX(0, MIN(1, progress)) animated:YES];
    } completion:^(JMScanReport *report, BOOL cancelled) {
        typeof(self) s = weakSelf;
        if (!s) return;
        s->_scanning = NO;
        s->_scanBtn.enabled = YES;
        [s->_scanBtn setTitle:@"⚡ 一键扫描" forState:UIControlStateNormal];
        s->_prog.hidden = YES; s->_progLabel.hidden = YES;
        if (report) {
            s->_report = report;
            [s reload];
            if (s.onFinished) s.onFinished(report);
        } else if (cancelled) {
            s->_progLabel.text = @"扫描已取消";
        }
    }];
}

- (void)filterChanged {
    NSInteger idx = _seg.selectedSegmentIndex;
    NSArray *all = _report.anomalies ?: @[];
    NSArray *matched = all;
    switch (idx) {
        case 1: matched = [all filteredArrayUsingPredicate:
                    [NSPredicate predicateWithBlock:^BOOL(JMAnomaly *a, NSDictionary *b) { return a.severity == JMSeverityCritical; }]];
                break;
        case 2: matched = [all filteredArrayUsingPredicate:
                    [NSPredicate predicateWithBlock:^BOOL(JMAnomaly *a, NSDictionary *b) { return a.severity == JMSeverityWarn; }]];
                break;
        case 3: matched = [all filteredArrayUsingPredicate:
                    [NSPredicate predicateWithBlock:^BOOL(JMAnomaly *a, NSDictionary *b) { return a.severity == JMSeverityInfo; }]];
                break;
        case 4: matched = [all filteredArrayUsingPredicate:
                    [NSPredicate predicateWithBlock:^BOOL(JMAnomaly *a, NSDictionary *b) { return a.isProcess && a.killable; }]];
                break;
        default: break;
    }
    /* 这一页的表格放在滚动视图里、高度按行数撑开：行数一多就会在主线程一次性
       建出上百个 Cell（每个都要画图标），点开「体检」的瞬间就卡住。
       只渲染最严重的前 MAX_SCAN_ROWS 条，其余用文案说明。 */
    static const NSUInteger MAX_SCAN_ROWS = 60;
    _matchedCount = matched.count;
    _filtered = matched.count > MAX_SCAN_ROWS
        ? [matched subarrayWithRange:NSMakeRange(0, MAX_SCAN_ROWS)]
        : matched;
    _heroHint.text = matched.count > MAX_SCAN_ROWS
        ? [NSString stringWithFormat:@"共 %lu 条，列表只显示最严重的前 %lu 条；左滑可结束第三方进程。",
             (unsigned long)matched.count, (unsigned long)MAX_SCAN_ROWS]
        : @"左滑可结束第三方进程；标「系统」的是系统服务，只做说明、不能结束。";
    [_tv reloadData];
    [self viewDidLayoutSubviews];
}

- (void)reload {
    if (_report) {
        _heroTitle.text = _report.criticalCount ? @"发现异常" : @"系统健康";
        _heroSub.text = [NSString stringWithFormat:
            @"检查 %lu 进程 / %lu 应用 / %lu 插件\n严重 %lu · 警告 %lu · 提示 %lu\n扫描于 %@",
            (unsigned long)_report.checkedProcs, (unsigned long)_report.checkedApps,
            (unsigned long)_report.checkedTweaks,
            (unsigned long)_report.criticalCount, (unsigned long)_report.warnCount,
            (unsigned long)(_report.anomalies.count - _report.criticalCount - _report.warnCount),
            [JMFormat timeAgo:_report.scannedAt]];
        _ring.progress = _report.healthScore / 100.0;
        _ring.centerTitle = [NSString stringWithFormat:@"%.0f", _report.healthScore];
        _ring.ringColor = [JMTheme colorForPercent:100 - _report.healthScore];
    }
    [self filterChanged];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _filtered.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    JMAppCell *c = [t dequeueReusableCellWithIdentifier:@"ano" forIndexPath:ip];
    [c configureWithAnomaly:_filtered[ip.row]];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    JMAnomaly *a = _filtered[ip.row];
    UIAlertController *al = [UIAlertController alertControllerWithTitle:a.title
        message:[NSString stringWithFormat:@"%@\n\n建议：%@", a.detail, a.suggestion]
        preferredStyle:UIAlertControllerStyleAlert];
    if (a.isProcess && a.killable && a.pid > 0) {
        [al addAction:[UIAlertAction actionWithTitle:@"结束该进程" style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *x) {
            if (a.bundleId && [[JMProtector shared] isProtected:a.bundleId]) {
                UIAlertController *w = [UIAlertController alertControllerWithTitle:@"已跳过"
                    message:@"该应用在保护名单中，不会结束。" preferredStyle:UIAlertControllerStyleAlert];
                [w addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:w animated:YES completion:nil];
                return;
            }
            int pid = a.pid;
            [JMRootBridge killPid:pid completion:^(BOOL ok) {
                [[JMCollector shared] refreshFastAsync:^(JMCollector *c) { [self doScan]; }];
            }];
        }]];
        if (a.bundleId) {
            BOOL prot = [[JMProtector shared] isProtected:a.bundleId];
            if (!prot) {
                [al addAction:[UIAlertAction actionWithTitle:@"加入保护名单" style:UIAlertActionStyleDefault
                                                    handler:^(UIAlertAction *x) {
                    [[JMProtector shared] addProtection:a.bundleId name:a.title];
                    [[JMProtector shared] setDaemonEnabled:YES];
                }]];
            }
        }
    }
    [al addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:al animated:YES completion:nil];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    JMAnomaly *a = _filtered[ip.row];
    if (!a.isProcess || !a.killable || a.pid <= 0) return nil;
    BOOL prot = a.bundleId && [[JMProtector shared] isProtected:a.bundleId];
    UIContextualAction *act = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
        title:(prot ? @"已保护" : @"结束")
        handler:^(UIContextualAction *x, UIView *v, void (^done)(BOOL)) {
        done(YES);
        if (prot) return;
        int pid = a.pid;
        [JMRootBridge killPid:pid completion:^(BOOL ok) {
            [[JMCollector shared] refreshFastAsync:^(JMCollector *c) { [self doScan]; }];
        }];
    }];
    act.image = [UIImage systemImageNamed:(prot ? @"lock.shield" : @"xmark.circle")];
    return [UISwipeActionsConfiguration configurationWithActions:@[act]];
}
@end