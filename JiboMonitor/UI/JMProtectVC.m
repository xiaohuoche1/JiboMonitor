#import "JMScreens.h"
#import "JMCollector.h"
#import "JMAudit.h"
#import "JMAppCell.h"
#import "JMLiquid.h"
#import "JMUpdater.h"
#import <objc/runtime.h>

/* ================= 保护名单 ================= */
@interface JMProtectVC () <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating> {
    UITableView *_tv;
    UISearchController *_sc;
    NSArray<JMAppInfo *> *_pool;
    NSArray<JMAppInfo *> *_data;
    UIView *_statusCard;
    UILabel *_statusTitle, *_statusSub;
    UISwitch *_switch;
    JMGlassView *_sysEntry;
    UILabel *_sysEntryLabel, *_sysEntrySub;
    JMGlassView *_updEntry;
    UILabel *_updLabel, *_updSub;
}
@end

@implementation JMProtectVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"更多";
    self.view.backgroundColor = [JMTheme bg];
    JMInstallBackdrop(self.view, [JMTheme ok], [JMTheme accent]);

    _statusCard = JMAddGlass(self.view, 20, [JMTheme ok]);

    _statusTitle = [UILabel new];
    _statusTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _statusTitle.textColor = [JMTheme text];
    [_statusCard addSubview:_statusTitle];

    _statusSub = [UILabel new];
    _statusSub.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
    _statusSub.textColor = [JMTheme sub];
    _statusSub.numberOfLines = 3;
    [_statusCard addSubview:_statusSub];

    _sysEntry = JMAddGlass(self.view, 18, [JMTheme mem]);
    _sysEntryLabel = [UILabel new];
    _sysEntryLabel.text = @"系统信息";
    _sysEntryLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _sysEntryLabel.textColor = [JMTheme text];
    [_sysEntry addSubview:_sysEntryLabel];

    _sysEntrySub = [UILabel new];
    _sysEntrySub.text = @"内存、存储、电池、热压力与实时网络";
    _sysEntrySub.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
    _sysEntrySub.textColor = [JMTheme sub];
    [_sysEntry addSubview:_sysEntrySub];

    _sysEntry.userInteractionEnabled = YES;
    [_sysEntry addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openSystem)]];

    _updEntry = JMAddGlass(self.view, 18, [JMTheme accent]);
    _updLabel = [UILabel new];
    _updLabel.text = @"检查更新";
    _updLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _updLabel.textColor = [JMTheme text];
    [_updEntry addSubview:_updLabel];

    _updSub = [UILabel new];
    _updSub.text = [NSString stringWithFormat:@"当前 %@ · 源内版本由软件源决定",
        [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @""];
    _updSub.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
    _updSub.textColor = [JMTheme sub];
    [_updEntry addSubview:_updSub];

    _updEntry.userInteractionEnabled = YES;
    [_updEntry addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openUpdate)]];

    _switch = [UISwitch new];
    _switch.onTintColor = [JMTheme ok];
    [_switch addTarget:self action:@selector(toggleDaemon) forControlEvents:UIControlEventValueChanged];
    [_statusCard addSubview:_switch];

    _tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tv.backgroundColor = [UIColor clearColor];
    _tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tv.rowHeight = 78;
    _tv.dataSource = self;
    _tv.delegate = self;
    [_tv registerClass:[JMAppCell class] forCellReuseIdentifier:@"p"];
    [self.view addSubview:_tv];

    _sc = [[UISearchController alloc] initWithSearchResultsController:nil];
    _sc.searchResultsUpdater = self;
    _sc.obscuresBackgroundDuringPresentation = NO;
    if (@available(iOS 13.0, *)) {
        _sc.searchBar.searchTextField.backgroundColor = [JMTheme cardAlt];
        _sc.searchBar.searchTextField.textColor = [JMTheme text];
    }
    self.navigationItem.searchController = _sc;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;

    [[JMCollector shared] refreshAllAsync:^(JMCollector *collector) {
        if (self.viewIfLoaded.window) [self reload];
    }];
    [self reload];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    /* 从别的页面改过保护状态、或守护进程刚被拉起时，回来要能看到最新值 */
    [self reload];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat y = self.view.safeAreaInsets.top + 8;
    _statusCard.frame = CGRectMake(14, y, w - 28, 96);
    _statusTitle.frame = CGRectMake(16, 14, w - 100, 20);
    _statusSub.frame = CGRectMake(16, 36, w - 100, 50);
    _switch.frame = CGRectMake(w - 28 - 16 - 51, 22, 51, 31);

    _sysEntry.frame = CGRectMake(14, CGRectGetMaxY(_statusCard.frame) + 10, w - 28, 58);
    _sysEntryLabel.frame = CGRectMake(18, 11, w - 80, 18);
    _sysEntrySub.frame = CGRectMake(18, 31, w - 80, 14);

    _updEntry.frame = CGRectMake(14, CGRectGetMaxY(_sysEntry.frame) + 10, w - 28, 58);
    _updLabel.frame = CGRectMake(18, 11, w - 80, 18);
    _updSub.frame = CGRectMake(18, 31, w - 80, 14);

    _tv.frame = CGRectMake(0, CGRectGetMaxY(_updEntry.frame) + 6, w,
                           self.view.bounds.size.height - CGRectGetMaxY(_updEntry.frame) - 6);
}
- (void)updateSearchResultsForSearchController:(UISearchController *)c { [self reload]; }

- (void)reload {
    JMCollector *col = [JMCollector shared];
    NSString *kw = _sc.searchBar.text;
    NSMutableArray *pool = [NSMutableArray arrayWithArray:col.apps];
    NSString *kwl = [kw lowercaseString];
    if (kwl.length) {
        NSMutableArray *f = [NSMutableArray array];
        for (JMAppInfo *a in pool) {
            if ([[a.displayName lowercaseString] containsString:kwl] ||
                [[a.bundleId lowercaseString] containsString:kwl]) [f addObject:a];
        }
        pool = f;
    }
    /* 先列受保护的，再列其余运行中的应用 */
    NSArray *entries = [JMProtector shared].entries;
    NSMutableDictionary<NSString *, JMAppInfo *> *byId = [NSMutableDictionary dictionaryWithCapacity:pool.count];
    for (JMAppInfo *a in pool) if (a.bundleId.length) byId[a.bundleId] = a;
    NSMutableArray *ordered = [NSMutableArray array];
    NSMutableSet *ids = [NSMutableSet set];
    for (JMProtectEntry *e in entries) {
        JMAppInfo *found = byId[e.bundleId];
        JMAppInfo *a = found ?: [JMAppInfo new];
        if (!found) {
            a.bundleId = e.bundleId;
            a.displayName = e.displayName;
            a.isRunning = NO;
        }
        [ordered addObject:a];
        [ids addObject:e.bundleId];
    }
    for (JMAppInfo *a in pool) {
        if ([ids containsObject:a.bundleId]) continue;
        [ordered addObject:a];
    }
    _data = ordered;

    BOOL running = [JMProtector shared].daemonRunning;
    _switch.on = running;
    NSString *helperIssue = [JMRootBridge helperProblem];
    _statusTitle.text = [NSString stringWithFormat:@"守护进程 %@", running ? @"运行中" : @"已停止"];
    if (helperIssue.length) {
        _statusSub.text = @"root 助手没就绪，守护进程开关暂时不可用：重装一次 deb 会带走 setuid 权限并自动修好。";
        _switch.enabled = NO;
    } else {
        _statusSub.text = running
            ? @"监测受保护进程，发现被结束会自动重新拉起；扫描与清理永远跳过受保护应用。"
            : @"开启后，被结束的受保护应用会被自动拉起。";
        _switch.enabled = YES;
    }
    [_tv reloadData];
}
- (void)openUpdate {
    [JMUpdater checkNowFrom:self];
}
- (void)openSystem {
    JMSystemVC *vc = [JMSystemVC new];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)toggleDaemon {
    _switch.enabled = NO;
    BOOL desired = _switch.on;
    [[JMProtector shared] setDaemonEnabled:desired completion:^(NSDictionary *result) {
        self->_switch.enabled = YES;
        if ([result[@"error"] length]) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"保护守护进程操作失败"
                message:result[@"error"] preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
        [self reload];
    }];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _data.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    JMAppCell *c = [t dequeueReusableCellWithIdentifier:@"p" forIndexPath:ip];
    JMAppInfo *a = _data[ip.row];
    [c configureWithApp:a sort:JMSortName rank:0];
    c.badgeView.image = [[JMProtector shared] isProtected:a.bundleId]
        ? [UIImage systemImageNamed:@"lock.shield.fill"] : nil;
    c.badgeView.tintColor = [JMTheme ok];
    if (!c.badgeView.image) c.badgeView.frame = CGRectZero;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    JMAppInfo *a = _data[ip.row];
    BOOL prot = [[JMProtector shared] isProtected:a.bundleId];
    if (prot) {
        [[JMProtector shared] removeProtection:a.bundleId];
    } else {
        [[JMProtector shared] addProtection:a.bundleId name:a.displayName];
        [[JMProtector shared] setDaemonEnabled:YES];
    }
    [self reload];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t
    trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    JMAppInfo *a = _data[ip.row];
    BOOL prot = [[JMProtector shared] isProtected:a.bundleId];
    UIContextualAction *act = [UIContextualAction contextualActionWithStyle:
        (prot ? UIContextualActionStyleDestructive : UIContextualActionStyleNormal)
        title:(prot ? @"取消保护" : @"保护")
        handler:^(UIContextualAction *x, UIView *v, void (^done)(BOOL)) {
        if (prot) [[JMProtector shared] removeProtection:a.bundleId];
        else { [[JMProtector shared] addProtection:a.bundleId name:a.displayName];
               [[JMProtector shared] setDaemonEnabled:YES]; }
        done(YES);
        [self reload];
    }];
    act.backgroundColor = prot ? [JMTheme danger] : [JMTheme ok];
    act.image = [UIImage systemImageNamed:(prot ? @"lock.open" : @"lock.shield")];
    return [UISwipeActionsConfiguration configurationWithActions:@[act]];
}
@end

/* ================= 系统页 ================= */
@interface JMSysCell : UITableViewCell {
    JMGlassView *_glass;
}
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *kLabel, *vLabel;
- (void)configure:(NSDictionary *)r;
@end

@implementation JMSysCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)ri {
    if ((self = [super initWithStyle:style reuseIdentifier:ri])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _glass = [[JMGlassView alloc] initWithRadius:18 tint:nil];
        self.backgroundView = _glass;

        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_iconView];

        _kLabel = [UILabel new];
        _kLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        _kLabel.textColor = [JMTheme text];
        [self.contentView addSubview:_kLabel];

        _vLabel = [UILabel new];
        _vLabel.font = [UIFont systemFontOfSize:10.5 weight:UIFontWeightRegular];
        _vLabel.textColor = [JMTheme sub];
        _vLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_vLabel];
    }
    return self;
}
- (void)configure:(NSDictionary *)r {
    _iconView.image = [UIImage systemImageNamed:r[@"i"]];
    _iconView.tintColor = r[@"c"];
    _kLabel.text = r[@"t"];
    _vLabel.text = r[@"v"];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    _glass.frame = CGRectInset(self.bounds, 10, 3.5);
    _iconView.frame = CGRectMake(22, (b.size.height - 22) / 2, 22, 22);
    _kLabel.frame = CGRectMake(56, 12, b.size.width - 56 - 24, 18);
    _vLabel.frame = CGRectMake(56, 31, b.size.width - 56 - 24, 14);
}
@end

@interface JMSystemVC () <UITableViewDataSource> {
    UITableView *_tv;
    NSMutableArray *_rows;
    UILabel *_heroLabel;
    UIView *_pillBox;
    UILabel *_pillLabel;
}
@end

@implementation JMSystemVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"系统";
    self.view.backgroundColor = [JMTheme bg];
    JMInstallBackdrop(self.view, [JMTheme mem], [JMTheme net]);

    _heroLabel = [UILabel new];
    _heroLabel.text = @"系统信息";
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

    _tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tv.backgroundColor = [UIColor clearColor];
    _tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tv.dataSource = self;
    _tv.rowHeight = 64;
    _tv.contentInset = UIEdgeInsetsMake(2, 0, 26, 0);
    [_tv registerClass:[JMSysCell class] forCellReuseIdentifier:@"sys"];
    [self.view addSubview:_tv];
    [self reload];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reload]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat y = self.view.safeAreaInsets.top + 2;
    _heroLabel.frame = CGRectMake(22, y, w - 44, 34);
    _heroLabel.font = [JMTheme font:(w >= 400 ? 27 : 26) weight:UIFontWeightHeavy];
    CGFloat pw = MIN(w - 44, [_pillLabel sizeThatFits:CGSizeMake(w - 80, 24)].width + 26);
    _pillBox.frame = CGRectMake(22, y + 40, pw, 24);
    _pillLabel.frame = CGRectMake(13, 0, pw - 26, 24);
    _tv.frame = CGRectMake(0, y + 74, w, self.view.bounds.size.height - y - 74);
}
- (void)reload {
    JMCollector *c = [JMCollector shared];
    JMSystemInfo *s = c.system;
    _pillLabel.text = [NSString stringWithFormat:@"%@ · iOS %@",
                       [JMFormat modelName:s.productType], s.systemVersion];
    _rows = [NSMutableArray array];
    [_rows addObject:@{@"t":@"设备", @"v":[NSString stringWithFormat:@"%@ · %@ · %@",
                        [JMFormat modelName:s.productType], s.socName, s.productType],
                       @"i":@"iphone.gen3", @"c":[JMTheme accent]}];
    [_rows addObject:@{@"t":@"系统", @"v":[NSString stringWithFormat:@"iOS %@ / 内核 %@", s.systemVersion, s.kernelVersion],
                       @"i":@"gear", @"c":[JMTheme mem]}];
    [_rows addObject:@{@"t":@"运行时长", @"v":[JMFormat duration:s.uptime],
                       @"i":@"clock", @"c":[JMTheme ok]}];
    [_rows addObject:@{@"t":@"内存", @"v":[NSString stringWithFormat:@"%@ / %@ · 压力 %.0f%%",
                        [JMFormat bytesShort:s.mem.used], [JMFormat bytesShort:s.mem.total], s.mem.pressure*100],
                       @"i":@"memorychip", @"c":[JMTheme mem]}];
    [_rows addObject:@{@"t":@"交换空间", @"v":[NSString stringWithFormat:@"%@ / %@",
                        [JMFormat bytesShort:s.mem.swapUsed], [JMFormat bytesShort:s.mem.swapTotal]],
                       @"i":@"arrow.left.arrow.right", @"c":[JMTheme sub]}];
    [_rows addObject:@{@"t":@"存储", @"v":[NSString stringWithFormat:@"%@ / %@ · 读%@ 写%@/s",
                        [JMFormat bytesShort:s.disk.used], [JMFormat bytesShort:s.disk.total],
                        [JMFormat bytesShort:s.disk.readBps], [JMFormat bytesShort:s.disk.writeBps]],
                       @"i":@"internaldrive", @"c":[JMTheme disk]}];
    [_rows addObject:@{@"t":@"电池", @"v":[NSString stringWithFormat:@"%.0f%% · 健康 %.0f%% · %d 循环",
                        s.battery.percent, s.battery.healthPercent, s.battery.cycleCount],
                       @"i":@"battery.75", @"c":[JMTheme battery]}];
    [_rows addObject:@{@"t":@"电池温度", @"v":[NSString stringWithFormat:@"%.1f°C · %.2fV · %.2fW",
                        s.battery.temperatureC, s.battery.voltageV, s.battery.powerW],
                       @"i":@"thermometer.medium", @"c":[JMTheme heat]}];
    [_rows addObject:@{@"t":@"热压力", @"v":[NSString stringWithFormat:@"等级 %d · 热度 %.0f/100",
                        s.thermalState, s.thermalLevel],
                       @"i":@"flame", @"c":[JMTheme heat]}];
    uint64_t rx = s.net.wifiRxBps + s.net.wwanRxBps;
    uint64_t tx = s.net.wifiTxBps + s.net.wwanTxBps;
    [_rows addObject:@{@"t":@"实时网络", @"v":[NSString stringWithFormat:@"↓%@  ↑%@ · %d 连接",
                        [JMFormat bytesShort:rx], [JMFormat bytesShort:tx], s.net.tcpConnections],
                       @"i":@"wifi", @"c":[JMTheme net]}];
    [_rows addObject:@{@"t":@"累计流量", @"v":[NSString stringWithFormat:@"WiFi %@ · 蜂窝 %@",
                        [JMFormat bytesShort:s.net.wifiIn + s.net.wifiOut],
                        [JMFormat bytesShort:s.net.wwanIn + s.net.wwanOut]],
                       @"i":@"antenna.radiowaves.left.and.right", @"c":[JMTheme net]}];
    [_rows addObject:@{@"t":@"崩溃日志", @"v":[NSString stringWithFormat:@"%lu 份", (unsigned long)s.crashCount],
                       @"i":@"exclamationmark.triangle", @"c":[JMTheme danger]}];
    [_rows addObject:@{@"t":@"统计", @"v":[NSString stringWithFormat:@"%lu 进程 · %lu 应用 · %lu 插件",
                        (unsigned long)s.procCount, (unsigned long)s.appCount, (unsigned long)s.tweakCount],
                       @"i":@"chart.bar", @"c":[JMTheme accent]}];
    [_tv reloadData];
    [self.view setNeedsLayout];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _rows.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    JMSysCell *c = [t dequeueReusableCellWithIdentifier:@"sys" forIndexPath:ip];
    [c configure:_rows[ip.row]];
    return c;
}
@end

/* ================= 根 TabBar ================= */
@implementation JMRootTBC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tabBar.barStyle = UIBarStyleBlack;
    if (@available(iOS 13.0, *)) {
        UITabBarAppearance *ap = [UITabBarAppearance new];
        [ap configureWithDefaultBackground];
        ap.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
        ap.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
        ap.shadowColor = [UIColor clearColor];
        self.tabBar.standardAppearance = ap;
        if (@available(iOS 15.0, *)) self.tabBar.scrollEdgeAppearance = ap;
    }
    self.tabBar.tintColor = [JMTheme accent];
    self.tabBar.unselectedItemTintColor = [JMTheme sub];

    JMOverviewVC *ov = [JMOverviewVC new];
    UINavigationController *n1 = [[UINavigationController alloc] initWithRootViewController:ov];
    n1.navigationBar.prefersLargeTitles = NO;
    ov.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"概览"
        image:[UIImage systemImageNamed:@"gauge"] tag:0];

    JMAppsVC *apps = [JMAppsVC new];
    apps.initialSort = @"cpu";
    UINavigationController *n2 = [[UINavigationController alloc] initWithRootViewController:apps];
    apps.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"应用"
        image:[UIImage systemImageNamed:@"square.grid.2x2"] tag:1];

    JMTweaksVC *tw = [JMTweaksVC new];
    UINavigationController *n3 = [[UINavigationController alloc] initWithRootViewController:tw];
    tw.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"插件"
        image:[UIImage systemImageNamed:@"puzzlepiece.extension"] tag:2];

    JMScanVC *scan = [JMScanVC new];
    UINavigationController *n4 = [[UINavigationController alloc] initWithRootViewController:scan];
    scan.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"体检"
        image:[UIImage systemImageNamed:@"stethoscope"] tag:3];

    JMProtectVC *prot = [JMProtectVC new];
    UINavigationController *n5 = [[UINavigationController alloc] initWithRootViewController:prot];
    prot.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"更多"
        image:[UIImage systemImageNamed:@"ellipsis.circle"] tag:4];

    self.viewControllers = @[n1, n2, n3, n4, n5];
    self.selectedIndex = 0;

    for (UINavigationController *n in self.viewControllers) {
        n.navigationBar.barStyle = UIBarStyleBlack;
        if (@available(iOS 13.0, *)) {
            UINavigationBarAppearance *ap = [UINavigationBarAppearance new];
            /* 透明导航栏：让背板直接透到状态栏下面，不然顶部会有一条硬边 */
            [ap configureWithTransparentBackground];
            ap.shadowColor = [UIColor clearColor];
            ap.titleTextAttributes = @{ NSForegroundColorAttributeName: [JMTheme text] };
            n.navigationBar.standardAppearance = ap;
            n.navigationBar.scrollEdgeAppearance = ap;
        }
        n.navigationBar.tintColor = [JMTheme accent];
    }
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    static BOOL once = NO;
    if (once) return;
    once = YES;
    /* 启动后错开两秒再查，不跟首屏采集抢网络和主线程 */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ [JMUpdater checkSilently]; });
}
@end