#import "JMAudit.h"
#import "JMCollector.h"
#import "JMInventory.h"
#include <sys/stat.h>
#include <signal.h>
#include <spawn.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <poll.h>
#include <time.h>
#include <math.h>
#include <sys/wait.h>
extern char **environ;

@implementation JMAnomaly
@end

/* 系统守护进程的异常：标出它是什么、能不能清，并且不允许从 UI 结束 */
static void JMAnnotateDaemon(JMAnomaly *a, JMSysProcInfo *sp) {
    if (!sp) return;
    a.systemDaemon = YES;
    a.procRole = sp.cnName;
    a.cleanHint = sp.cleanHint;
    a.cleanLevel = sp.level;
    a.killable = NO;
    a.isProcess = NO;
}

@implementation JMScanReport
- (NSString *)plainSummary {
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"扫描完成：检查 %lu 个进程 / %lu 个应用 / %lu 个插件\n",
        (unsigned long)_checkedProcs, (unsigned long)_checkedApps, (unsigned long)_checkedTweaks];
    [s appendFormat:@"整机健康分 %.0f / 100\n", _healthScore];
    [s appendFormat:@"严重 %lu 项，警告 %lu 项\n\n", (unsigned long)_criticalCount, (unsigned long)_warnCount];
    for (JMAnomaly *a in _anomalies) {
        NSString *tag = a.severity == JMSeverityCritical ? @"【严重】" :
                        (a.severity == JMSeverityWarn ? @"【警告】" : @"【提示】");
        [s appendFormat:@"%@%@\n  %@\n", tag, a.title, a.detail];
        if (a.cleanHint.length) [s appendFormat:@"  清理：%@\n", a.cleanHint];
        [s appendFormat:@"  建议：%@\n", a.suggestion];
    }
    return s;
}
@end

@implementation JMProtectEntry
@end

/* ================= 检测器 ================= */
@interface JMAnomalyDetector () {
    NSMutableDictionary<NSNumber *, NSMutableArray<NSNumber *> *> *_cpuHist;
    NSMutableDictionary<NSNumber *, NSMutableArray<NSNumber *> *> *_memHist;
    NSUInteger _samples;
}
@property (nonatomic, strong) NSArray<JMAnomaly *> *lastAnomalies;
@end

@implementation JMAnomalyDetector
+ (instancetype)shared {
    static JMAnomalyDetector *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ s = [JMAnomalyDetector new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) {
        _cpuHist = [NSMutableDictionary new];
        _memHist = [NSMutableDictionary new];
    }
    return self;
}

- (void)push:(NSMutableDictionary<NSNumber *, NSMutableArray<NSNumber *> *> *)map
          key:(NSNumber *)key value:(double)v cap:(NSUInteger)cap {
    if (!key) return;
    NSMutableArray *arr = map[key];
    if (!arr) { arr = [NSMutableArray new]; map[key] = arr; }
    [arr addObject:@(v)];
    while (arr.count > cap) [arr removeObjectAtIndex:0];
}

- (void)feed:(NSArray<JMProcInfo *> *)procs apps:(NSArray<JMAppInfo *> *)apps tweaks:(NSArray<JMTweakInfo *> *)tweaks {
    _samples++;
    for (JMProcInfo *p in procs) {
        [self push:_cpuHist key:@(p.pid) value:p.cpuPercent cap:14];
        [self push:_memHist key:@(p.pid) value:(double)p.memPhys cap:14];
    }
    /* 清理已死进程 */
    NSMutableSet *alive = [NSMutableSet set];
    for (JMProcInfo *p in procs) [alive addObject:@(p.pid)];
    for (NSNumber *k in _cpuHist.allKeys) if (![alive containsObject:k]) [_cpuHist removeObjectForKey:k];
    for (NSNumber *k in _memHist.allKeys) if (![alive containsObject:k]) [_memHist removeObjectForKey:k];
}

- (double)avg:(NSArray<NSNumber *> *)a {
    if (a.count == 0) return 0;
    double s = 0; for (NSNumber *n in a) s += n.doubleValue;
    return s / a.count;
}
- (double)slope:(NSArray<NSNumber *> *)a {
    if (a.count < 3) return 0;
    NSUInteger n = a.count;
    double sx = 0, sy = 0, sxy = 0, sxx = 0;
    for (NSUInteger i = 0; i < n; i++) {
        double x = (double)i, y = a[i].doubleValue;
        sx += x; sy += y; sxy += x * y; sxx += x * x;
    }
    double denom = n * sxx - sx * sx;
    if (fabs(denom) < 1e-9) return 0;
    return (n * sxy - sx * sy) / denom;
}

- (JMScanReport *)analyzeWithSystem:(JMSystemInfo *)sys
                               procs:(NSArray<JMProcInfo *> *)procs
                                apps:(NSArray<JMAppInfo *> *)apps
                              tweaks:(NSArray<JMTweakInfo *> *)tweaks {
    NSMutableArray<JMAnomaly *> *list = [NSMutableArray array];
    uint64_t memTotal = sys.mem.total ?: 1;
    uint64_t diskTotal = sys.disk.total ?: 1;

    NSMutableDictionary<NSNumber *, JMAppInfo *> *appByPid = [NSMutableDictionary new];
    for (JMAppInfo *a in apps) if (a.pid > 0) appByPid[@(a.pid)] = a;

    /* 全机计费能耗，用来算每个进程的占比（别拿绝对焦耳数吓人） */
    double totalEnergyJ = 0;
    NSMutableArray<JMProcInfo *> *daemonProcs = [NSMutableArray array];
    for (JMProcInfo *p in procs) if (p.hasEnergy) totalEnergyJ += p.energyJoules;

    /* --- 逐进程 --- */
    for (JMProcInfo *p in procs) {
        JMAppInfo *owner = appByPid[@(p.pid)];
        NSString *disp = owner.displayName.length ? owner.displayName : p.name;
        JMSysProcInfo *sp = owner ? nil : [JMSysProcTable infoForName:p.name];
        NSUInteger markIdx = list.count;

        /* 1. CPU 长期满载 */
        NSArray *ch = _cpuHist[@(p.pid)];
        double avgCpu = [self avg:ch];
        if (_samples >= 4 && avgCpu > 45.0 && p.cpuPercent > 30.0) {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyCpuSpin;
            a.severity = avgCpu > 85 ? JMSeverityCritical : JMSeverityWarn;
            a.title = [NSString stringWithFormat:@"%@ CPU 持续高位", disp];
            a.detail = [NSString stringWithFormat:@"近 %lu 次采样均值 %.0f%%（当前 %.0f%%），单进程占用 %.1f 个核心",
                        (unsigned long)ch.count, avgCpu, p.cpuPercent, p.cpuPercent / 100.0];
            a.suggestion = @"确认是否为后台刷新/计算任务；持续不解可结束进程（保护名单中的进程已自动跳过）";
            a.pid = p.pid; a.bundleId = owner.bundleId;
            a.score = MIN(100, avgCpu);
            a.killable = p.pid != getpid();
            a.isProcess = YES; a.icon = owner.icon;
            a.metricText = [NSString stringWithFormat:@"CPU %.0f%%", p.cpuPercent];
            [list addObject:a];
        }

        /* 2. 内存异常 */
        if (p.memPhys > 0) {
            double ratio = (double)p.memPhys / (double)memTotal;
            if (ratio > 0.22 || p.memPhys > 900ull * 1024 * 1024) {
                JMAnomaly *a = [JMAnomaly new];
                a.kind = JMAnomalyMemoryHog;
                a.severity = ratio > 0.35 ? JMSeverityCritical : JMSeverityWarn;
                a.title = [NSString stringWithFormat:@"%@ 内存占用过大", disp];
                a.detail = [NSString stringWithFormat:@"物理占用 %.0f MB，占整机 %.1f%%",
                            p.memPhys / 1048576.0, ratio * 100];
                a.suggestion = @"大型应用/游戏属正常；若为后台应用可结束进程释放内存";
                a.pid = p.pid; a.bundleId = owner.bundleId;
                a.score = MIN(100, ratio * 200);
                a.killable = p.pid != getpid();
                a.isProcess = YES; a.icon = owner.icon;
                a.metricText = [NSString stringWithFormat:@"%.0f MB", p.memPhys / 1048576.0];
                [list addObject:a];
            }
        }

        /* 3. 内存泄漏趋势 */
        NSArray *mh = _memHist[@(p.pid)];
        if (mh.count >= 6) {
            double sl = [self slope:mh];   // bytes / 采样
            if (sl > 1.2 * 1024 * 1024) {  // 每次采样增长 >1.2MB
                JMAnomaly *a = [JMAnomaly new];
                a.kind = JMAnomalyMemoryLeak;
                a.severity = sl > 6 * 1024 * 1024 ? JMSeverityCritical : JMSeverityWarn;
                a.title = [NSString stringWithFormat:@"%@ 内存疑似泄漏", disp];
                a.detail = [NSString stringWithFormat:@"每次采样增长约 %.1f MB，%lu 次累计 %.0f MB",
                            sl / 1048576.0, (unsigned long)mh.count,
                            (((NSNumber *)mh.lastObject).doubleValue - ((NSNumber *)mh.firstObject).doubleValue) / 1048576.0];
                a.suggestion = @"重启该应用可释放；插件导致的泄漏请检查该应用注入的插件";
                a.pid = p.pid; a.bundleId = owner.bundleId;
                a.score = MIN(100, sl / (6 * 1048576.0) * 100);
                a.killable = p.pid != getpid();
                a.isProcess = YES; a.icon = owner.icon;
                a.metricText = [NSString stringWithFormat:@"+%.1f MB/次", sl / 1048576.0];
                [list addObject:a];
            }
        }

        /* 4. 真实能耗异常 */
        if (p.hasEnergy && p.energyJoules > 0.2) {
            if (sp) {
                /* 系统守护进程单独汇总：它们是常驻，不该跟第三方抢「严重」名额 */
                [daemonProcs addObject:p];
            } else {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyEnergyDrain;
            a.severity = p.energyJoules > 2.0 ? JMSeverityCritical : JMSeverityWarn;
            a.title = [NSString stringWithFormat:@"%@ 耗电偏高", disp];
            a.detail = [NSString stringWithFormat:@"内核计费能耗 %.3f J，耗电指数 %.0f/100",
                        p.energyJoules, p.powerScore];
            a.suggestion = @"高能耗常伴随高 CPU/GPU；可限制后台刷新或结束进程";
            a.pid = p.pid; a.bundleId = owner.bundleId;
            a.score = p.powerScore;
            a.killable = p.pid != getpid();
            a.isProcess = YES; a.icon = owner.icon;
            a.metricText = [NSString stringWithFormat:@"%.2f J", p.energyJoules];
            [list addObject:a];
            }
        }

        /* 5. 僵尸 / 孤儿（守护进程不算孤儿，别建议人杀） */
        if (!sp && p.ppid == 1 && p.isApp == NO && [p.owner isEqualToString:@"root"] &&
            p.cpuPercent < 0.5 && p.memPhys < 8ull * 1024 * 1024 && p.uptime > 60) {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyZombie;
            a.severity = JMSeverityInfo;
            a.title = [NSString stringWithFormat:@"孤儿进程 %@", p.name];
            a.detail = [NSString stringWithFormat:@"PID %d 父进程已退出，内存 %.1f MB，运行 %.0f 分钟",
                        p.pid, p.memPhys / 1048576.0, p.uptime / 60];
            a.suggestion = @"无实际用途的残留进程可安全结束";
            a.pid = p.pid;
            a.score = 20;
            a.killable = p.pid != getpid();
            a.isProcess = YES;
            a.metricText = [NSString stringWithFormat:@"PID %d", p.pid];
            [list addObject:a];
        }

        /* 本进程刚产生的异常：若是系统守护进程，统一标注作用与清理结论 */
        if (sp && list.count > markIdx) {
            for (NSUInteger i = markIdx; i < list.count; i++) JMAnnotateDaemon(list[i], sp);
        }
    }

    /* 4b. 系统守护进程汇总：逐个标出「是什么 / 能不能清」，但只列耗能最高的前 12 个，
           其余合成一条。旧版把它们按绝对值判成「严重」，一屏红字全是系统常驻。 */
    if (daemonProcs.count) {
        [daemonProcs sortUsingComparator:^NSComparisonResult(JMProcInfo *x, JMProcInfo *y) {
            if (x.energyJoules == y.energyJoules) return NSOrderedSame;
            return x.energyJoules > y.energyJoules ? NSOrderedAscending : NSOrderedDescending;
        }];
        static const NSUInteger kTopDaemonRows = 12;
        NSUInteger shown = MIN(kTopDaemonRows, daemonProcs.count);
        double restJ = 0;
        NSUInteger restN = 0;
        for (NSUInteger i = 0; i < daemonProcs.count; i++) {
            JMProcInfo *p = daemonProcs[i];
            JMSysProcInfo *sp = [JMSysProcTable infoForName:p.name];
            if (!sp) continue;
            if (i >= shown) { restJ += p.energyJoules; restN++; continue; }
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyEnergyDrain;
            a.severity = JMSeverityInfo;
            a.title = [NSString stringWithFormat:@"%@（%@）", p.name, sp.cnName];
            a.detail = [NSString stringWithFormat:@"%@ · 内核计费 %.2f J，占全机 %.1f%%",
                        sp.purpose, p.energyJoules,
                        totalEnergyJ > 0 ? p.energyJoules / totalEnergyJ * 100.0 : 0];
            a.suggestion = sp.advice;
            a.pid = p.pid;
            a.score = totalEnergyJ > 0 ? MIN(100.0, p.energyJoules / totalEnergyJ * 100.0) : 0;
            a.metricText = [NSString stringWithFormat:@"%.2f J", p.energyJoules];
            JMAnnotateDaemon(a, sp);
            [list addObject:a];
        }
        if (restN > 0) {
            JMSysProcInfo *fake = [JMSysProcInfo new];
            fake.name = @"";
            fake.cnName = @"系统服务";
            fake.purpose = @"其余 launchd 常驻服务";
            fake.level = JMCleanNever;
            fake.cleanHint = @"不能清理 · 系统常驻，结束会立刻重生";
            fake.advice = @"这些不在可清理范围，不用处理";
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyEnergyDrain;
            a.severity = JMSeverityInfo;
            a.title = [NSString stringWithFormat:@"其余 %lu 个系统服务", (unsigned long)restN];
            a.detail = [NSString stringWithFormat:@"合计 %.1f J，占全机 %.1f%%，均为常驻服务",
                        restJ, totalEnergyJ > 0 ? restJ / totalEnergyJ * 100.0 : 0];
            a.suggestion = fake.advice;
            a.score = totalEnergyJ > 0 ? MIN(100.0, restJ / totalEnergyJ * 100.0) : 0;
            a.metricText = [NSString stringWithFormat:@"%.1f J", restJ];
            JMAnnotateDaemon(a, fake);
            [list addObject:a];
        }
    }

    /* 6. 整机热压力 */
    if (sys.thermalState >= 2 || sys.thermalLevel > 70) {
        JMAnomaly *a = [JMAnomaly new];
        a.kind = JMAnomalyThermalCritical;
        a.severity = sys.thermalState == 3 ? JMSeverityCritical : JMSeverityWarn;
        a.title = @"机身热压力过高";
        a.detail = [NSString stringWithFormat:@"系统热压力等级 %d，热度指数 %.0f/100，负载 %.2f %.2f %.2f",
                    sys.thermalState, sys.thermalLevel, sys.load1, sys.load5, sys.load15];
        a.suggestion = @"结束高 CPU 进程、暂停充电或降低屏幕亮度可快速降温";
        a.score = sys.thermalLevel;
        a.isProcess = NO;
        a.metricText = [NSString stringWithFormat:@"热度 %.0f", sys.thermalLevel];
        [list addObject:a];
    }

    /* 7. 存储大户 */
    for (JMAppInfo *a0 in apps) {
        double ratio = (double)a0.totalSize / (double)diskTotal;
        if (a0.totalSize > 2ull * 1024 * 1024 * 1024 || ratio > 0.06) {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyDiskHog;
            a.severity = a0.totalSize > 8ull * 1024 * 1024 * 1024 ? JMSeverityWarn : JMSeverityInfo;
            a.title = [NSString stringWithFormat:@"%@ 占用存储 %.1f GB", a0.displayName, a0.totalSize / 1073741824.0];
            a.detail = [NSString stringWithFormat:@"包体 %.1f MB + 数据 %.1f MB",
                        a0.bundleSize / 1048576.0, a0.dataSize / 1048576.0];
            a.suggestion = @"清理应用内缓存或在系统设置里删除数据";
            a.bundleId = a0.bundleId;
            a.score = MIN(100, a0.totalSize / (8.0 * 1073741824.0) * 100);
            a.isProcess = NO; a.icon = a0.icon;
            a.metricText = [NSString stringWithFormat:@"%.1f GB", a0.totalSize / 1073741824.0];
            [list addObject:a];
        }
    }

    /* 8. 流量大户 */
    for (JMAppInfo *a0 in apps) {
        if (a0.netTotal > 300ull * 1024 * 1024) {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyNetHog;
            a.severity = a0.netTotal > 2ull * 1024 * 1024 * 1024 ? JMSeverityCritical : JMSeverityWarn;
            a.title = [NSString stringWithFormat:@"%@ 流量消耗偏大", a0.displayName];
            a.detail = [NSString stringWithFormat:@"累计 %.1f MB", a0.netTotal / 1048576.0];
            a.suggestion = @"关闭该应用后台网络权限，或使用蜂窝数据时限制其联网";
            a.bundleId = a0.bundleId;
            a.score = MIN(100, a0.netTotal / (2.0 * 1073741824.0) * 100);
            a.isProcess = NO; a.icon = a0.icon;
            a.metricText = [NSString stringWithFormat:@"%.1f MB", a0.netTotal / 1048576.0];
            [list addObject:a];
        }
    }

    /* 9. 崩溃日志堆积 */
    if (sys.crashCount >= 20) {
        JMAnomaly *a = [JMAnomaly new];
        a.kind = JMAnomalyCrashLoop;
        a.severity = sys.crashCount >= 60 ? JMSeverityCritical : JMSeverityWarn;
        a.title = @"崩溃日志堆积";
        a.detail = [NSString stringWithFormat:@"CrashReporter 中 %lu 份日志，可能存在反复崩溃的进程",
                    (unsigned long)sys.crashCount];
        a.suggestion = @"逐份核对崩溃进程名，定位异常插件后卸载";
        a.score = MIN(100, sys.crashCount * 1.5);
        a.isProcess = NO;
        a.metricText = [NSString stringWithFormat:@"%lu 份", (unsigned long)sys.crashCount];
        [list addObject:a];
    }

    /* 10. 插件冲突：同一 App 注入多个插件 */
    NSMutableDictionary<NSString *, NSMutableArray<JMTweakInfo *> *> *byTarget = [NSMutableDictionary new];
    for (JMTweakInfo *t in tweaks) {
        if (!t.filterDesc.length) continue;
        for (NSString *b in [t.filterDesc componentsSeparatedByString:@", "]) {
            NSString *k = [b stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (!k.length) continue;
            NSMutableArray *arr = byTarget[k];
            if (!arr) { arr = [NSMutableArray new]; byTarget[k] = arr; }
            [arr addObject:t];
        }
    }
    for (NSString *bid in byTarget) {
        NSArray *ts = byTarget[bid];
        if (ts.count < 3) continue;
        JMAnomaly *a = [JMAnomaly new];
        a.kind = JMAnomalyTweakConflict;
        a.severity = ts.count >= 5 ? JMSeverityWarn : JMSeverityInfo;
        NSMutableString *nm = [NSMutableString string];
        for (JMTweakInfo *t in [ts subarrayWithRange:NSMakeRange(0, MIN(6u, ts.count))]) {
            [nm appendFormat:@"%@ ", t.name];
        }
        a.title = [NSString stringWithFormat:@"%@ 注入了 %lu 个插件", bid, (unsigned long)ts.count];
        a.detail = nm;
        a.suggestion = @"注入插件过多会叠加发热与内存开销，建议按需保留";
        a.bundleId = bid;
        a.score = MIN(100, ts.count * 14.0);
        a.isProcess = NO;
        a.metricText = [NSString stringWithFormat:@"%lu 个", (unsigned long)ts.count];
        [list addObject:a];
    }

    /* 11. 未登记 dylib */
    for (JMTweakInfo *t in tweaks) {
        if ([t.section isEqualToString:@"未登记 dylib"]) {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyStrayDylib;
            a.severity = JMSeverityWarn;
            a.title = [NSString stringWithFormat:@"残留 dylib：%@", t.name];
            a.detail = [NSString stringWithFormat:@"%.1f KB，位于 %@", t.dylibSize / 1024.0, t.dylibPath ?: @"?"];
            a.suggestion = @"不在 dpkg 数据库内的 dylib 通常是卸载残留，可删除避免连锁注入";
            a.score = 45;
            a.isProcess = NO;
            a.metricText = [NSString stringWithFormat:@"%.0f KB", t.dylibSize / 1024.0];
            [list addObject:a];
        }
    }

    /* 12. 后台驻留高耗 */
    for (JMAppInfo *a0 in apps) {
        if (!a0.isRunning || !a0.proc) continue;
        if (a0.proc.cpuPercent > 8 && a0.proc.cpuPercent < 45) {
            JMAnomaly *a = [JMAnomaly new];
            a.kind = JMAnomalyBgDrain;
            a.severity = JMSeverityInfo;
            a.title = [NSString stringWithFormat:@"%@ 后台仍有活动", a0.displayName];
            a.detail = [NSString stringWithFormat:@"CPU %.1f%%，内存 %.0f MB",
                        a0.proc.cpuPercent, a0.proc.memPhys / 1048576.0];
            a.suggestion = @"非常用应用可结束进程，减少静默耗电";
            a.pid = a0.pid; a.bundleId = a0.bundleId;
            a.score = a0.proc.cpuPercent;
            a.killable = YES;
            a.isProcess = YES; a.icon = a0.icon;
            a.metricText = [NSString stringWithFormat:@"CPU %.1f%%", a0.proc.cpuPercent];
            [list addObject:a];
        }
    }

    [list sortUsingComparator:^NSComparisonResult(JMAnomaly *a, JMAnomaly *b) {
        if (a.severity != b.severity) return a.severity > b.severity ? NSOrderedAscending : NSOrderedDescending;
        if (fabs(a.score - b.score) > 0.01) return a.score > b.score ? NSOrderedAscending : NSOrderedDescending;
        return [a.title localizedCompare:b.title];
    }];

    JMScanReport *r = [JMScanReport new];
    r.anomalies = list;
    r.scannedAt = [NSDate timeIntervalSinceReferenceDate];
    r.checkedProcs = procs.count;
    r.checkedApps = apps.count;
    r.checkedTweaks = tweaks.count;
    NSUInteger crit = 0, warn = 0;
    double penalty = 0;
    for (JMAnomaly *a in list) {
        if (a.systemDaemon) continue;   /* 系统常驻不是异常，别扣健康分 */
        if (a.severity == JMSeverityCritical) { crit++; penalty += 9; }
        else if (a.severity == JMSeverityWarn) { warn++; penalty += 3.5; }
        else penalty += 1;
    }
    r.criticalCount = crit;
    r.warnCount = warn;
    r.healthScore = MAX(0.0, MIN(100.0, 100.0 - penalty));
    self.lastAnomalies = list;
    return r;
}
@end

/* ================= 进程保护 ================= */
@interface JMProtector ()
/* Runs helper off-main; completion is delivered on main. */
- (void)setDaemonEnabled:(BOOL)on completion:(void (^)(NSDictionary * _Nullable result))completion;
@end

@implementation JMProtector {
    NSMutableDictionary<NSString *, JMProtectEntry *> *_map;
}
+ (instancetype)shared {
    static JMProtector *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ s = [JMProtector new]; });
    return s;
}
- (instancetype)init {
    if ((self = [super init])) {
        _map = [NSMutableDictionary new];
        [self reload];
    }
    return self;
}
- (NSArray<JMProtectEntry *> *)entries {
    return [_map.allValues sortedArrayUsingComparator:^NSComparisonResult(JMProtectEntry *a, JMProtectEntry *b) {
        return [a.displayName localizedCompare:b.displayName];
    }];
}
- (NSString *)protectFilePath {
    return @"/var/mobile/Library/Preferences/com.jibo.monitor.protect.plist";
}
- (void)reload {
    [_map removeAllObjects];
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:[self protectFilePath]];
    if (![d isKindOfClass:[NSDictionary class]]) return;
    NSUInteger loaded = 0;
    for (NSString *bid in d) {
        if (![bid isKindOfClass:[NSString class]] || bid.length == 0 || bid.length > 255 || loaded >= 2048) continue;
        JMProtectEntry *e = [JMProtectEntry new];
        e.bundleId = bid;
        NSString *name = [d[bid][@"name"] isKindOfClass:[NSString class]] ? d[bid][@"name"] : bid;
        e.displayName = name.length > 256 ? [name substringToIndex:256] : name;
        e.pid = [d[bid][@"pid"] intValue];
        e.addedAt = [d[bid][@"addedAt"] doubleValue];
        e.respawnCount = [d[bid][@"respawn"] unsignedIntegerValue];
        _map[bid] = e;
        loaded++;
    }
}
- (void)flush {
    NSMutableDictionary *d = [NSMutableDictionary new];
    for (JMProtectEntry *e in _map.allValues) {
        d[e.bundleId] = @{ @"name": e.displayName ?: e.bundleId,
                           @"pid": @(e.pid),
                           @"addedAt": @(e.addedAt),
                           @"respawn": @(e.respawnCount) };
    }
    [d writeToFile:[self protectFilePath] atomically:YES];
    /* 同步给守护进程 */
    NSString *dp = @"/var/mobile/Library/Preferences/com.jibo.monitor.protect.sync";
    NSMutableString *s = [NSMutableString string];
    for (JMProtectEntry *e in _map.allValues) {
        [s appendFormat:@"%@\n", e.bundleId];
    }
    [s writeToFile:dp atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
- (BOOL)addProtection:(NSString *)bundleId name:(NSString *)name {
    if (![bundleId isKindOfClass:[NSString class]] || bundleId.length == 0 || bundleId.length > 255) return NO;
    if (_map[bundleId]) return YES;
    if (_map.count >= 2048) return NO;
    JMProtectEntry *e = [JMProtectEntry new];
    e.bundleId = bundleId;
    NSString *safeName = [name isKindOfClass:[NSString class]] && name.length ? name : bundleId;
    e.displayName = safeName.length > 256 ? [safeName substringToIndex:256] : safeName;
    e.addedAt = [NSDate timeIntervalSinceReferenceDate];
    _map[bundleId] = e;
    [self flush];
    return YES;
}
- (BOOL)removeProtection:(NSString *)bundleId {
    if (!_map[bundleId]) return NO;
    [_map removeObjectForKey:bundleId];
    [self flush];
    return YES;
}
- (BOOL)isProtected:(NSString *)bundleId {
    return bundleId.length && _map[bundleId] != nil;
}
- (BOOL)daemonRunning {
    NSString *pidFile = @"/var/mobile/Library/Preferences/com.jibo.monitor.protect.pid";
    NSString *txt = [NSString stringWithContentsOfFile:pidFile encoding:NSUTF8StringEncoding error:nil];
    int pid = txt.intValue;
    if (pid <= 0) return NO;
    return kill(pid, 0) == 0;
}
- (void)setDaemonEnabled:(BOOL)on {
    [self setDaemonEnabled:on completion:nil];
}
- (void)setDaemonEnabled:(BOOL)on completion:(nullable void (^)(NSDictionary * _Nullable result))completion {
    static dispatch_queue_t daemonQueue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ daemonQueue = dispatch_queue_create("com.jibo.monitor.protection-helper", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(daemonQueue, ^{
        NSString *verb = on ? @"protect-start" : @"protect-stop";
        NSDictionary *result = [JMRootBridge runJSON:@[ verb ] timeout:6.0];
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(result); });
    });
}
@end

/* ================= root 助手桥 ================= */
@implementation JMRootBridge
/* 助手可能落在三种前缀下：rootful 的 /、rootless 的 /var/jb、
   roothide 的 /var/containers/Bundle/tweaksupport（隐根没有 /var/jb）。 */
+ (NSArray<NSString *> *)helperPrefixes {
    NSMutableArray *ps = [NSMutableArray array];
    NSString *jb = [[[NSProcessInfo processInfo] environment] objectForKey:@"JB_ROOT_PATH"];
    if (jb.length) [ps addObject:jb];
    [ps addObjectsFromArray:@[ @"/var/jb", @"/var/containers/Bundle/tweaksupport", @"" ]];
    return ps;
}
+ (NSArray<NSString *> *)helperCandidates {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *p in [self helperPrefixes]) {
        for (NSString *rel in @[ @"/usr/bin/jibo-jmctl", @"/usr/bin/jmctl",
                                 @"/usr/local/bin/jmctl" ]) {
            [out addObject:[p stringByAppendingString:rel]];
        }
    }
    return out;
}
+ (nullable NSString *)helperPath {
    for (NSString *c in [self helperCandidates]) {
        if ([[NSFileManager defaultManager] isExecutableFileAtPath:c]) return c;
    }
    return nil;
}
+ (BOOL)helperIsSetuid:(NSString *)path {
    struct stat st;
    if (!path.length || stat(path.fileSystemRepresentation, &st) != 0) return NO;
    return (st.st_mode & S_ISUID) != 0;
}
+ (BOOL)available {
    NSString *p = [self helperPath];
    return p.length && [[NSFileManager defaultManager] isExecutableFileAtPath:p];
}
/* 说不清原因就没法修：把「找不到」和「找到了但没 setuid」分开报 */
+ (nullable NSString *)helperProblem {
    NSString *p = [self helperPath];
    if (!p) {
        return @"找不到 root 助手 jibo-jmctl。\n已查过 /usr/bin、/var/jb/usr/bin、"
               @"/var/containers/Bundle/tweaksupport/usr/bin。\n重装一次 deb（会顺带修好权限）。";
    }
    if (![self helperIsSetuid:p]) {
        return [NSString stringWithFormat:
            @"助手在 %@，但没有 setuid root 权限，进程提不了权。\n重装一次 deb 即可（postinst 会 chmod 4755）。", p];
    }
    return nil;
}

/* Run an argv vector (never a shell) with a hard wall-clock and output bound. */
static NSTimeInterval jm_monotonic_time(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (NSTimeInterval)ts.tv_sec + (NSTimeInterval)ts.tv_nsec / 1e9;
}

static NSDictionary *jm_run_cmd(NSArray<NSString *> *argv, NSTimeInterval timeoutSec) {
    if (argv.count == 0) return nil;
    int fds[2];
    if (pipe(fds) != 0) return nil;
    posix_spawn_file_actions_t fa;
    posix_spawnattr_t attr;
    if (posix_spawn_file_actions_init(&fa) != 0 || posix_spawnattr_init(&attr) != 0) {
        close(fds[0]); close(fds[1]); return nil;
    }
    posix_spawn_file_actions_adddup2(&fa, fds[1], STDOUT_FILENO);
    posix_spawn_file_actions_adddup2(&fa, fds[1], STDERR_FILENO);
    posix_spawn_file_actions_addclose(&fa, fds[0]);
    posix_spawn_file_actions_addclose(&fa, fds[1]);
    /* Kill the helper and any descendants that inherit its output pipe. */
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    posix_spawnattr_setpgroup(&attr, 0);

    NSUInteger n = argv.count;
    char **args = calloc(n + 1, sizeof(char *));
    if (!args) {
        posix_spawn_file_actions_destroy(&fa); posix_spawnattr_destroy(&attr);
        close(fds[0]); close(fds[1]); return nil;
    }
    BOOL validArgs = YES;
    for (NSUInteger i = 0; i < n; i++) {
        const char *utf8 = argv[i].UTF8String;
        if (!utf8 || !(args[i] = strdup(utf8))) { validArgs = NO; break; }
    }
    pid_t pid = 0;
    int rc = validArgs ? posix_spawn(&pid, args[0], &fa, &attr, args, environ) : ENOMEM;
    posix_spawn_file_actions_destroy(&fa);
    posix_spawnattr_destroy(&attr);
    for (NSUInteger i = 0; i < n; i++) free(args[i]);
    free(args);
    if (rc != 0) { close(fds[0]); close(fds[1]); return nil; }

    close(fds[1]);
    int flags = fcntl(fds[0], F_GETFL, 0);
    if (flags >= 0) fcntl(fds[0], F_SETFL, flags | O_NONBLOCK);
    NSMutableData *data = [NSMutableData data];
    const NSUInteger maxOutput = 1024 * 1024;
    NSTimeInterval limit = timeoutSec > 0 ? timeoutSec : 0.01;
    NSTimeInterval deadline = jm_monotonic_time() + limit;
    int status = 0;
    BOOL reaped = NO, statusValid = NO, eof = NO, timedOut = NO;
    char buf[4096];
    while (!(reaped && eof)) {
        NSTimeInterval remain = deadline - jm_monotonic_time();
        if (remain <= 0) { timedOut = YES; break; }
        struct pollfd pfd = { eof ? -1 : fds[0], POLLIN | POLLHUP | POLLERR, 0 };
        int ms = (int)ceil(MIN(remain * 1000.0, 1000.0));
        int pr;
        do { pr = poll(&pfd, 1, ms); } while (pr < 0 && errno == EINTR);
        if (pr < 0) { timedOut = YES; break; }
        if (pr > 0 && !eof) {
            for (;;) {
                ssize_t got = read(fds[0], buf, sizeof(buf));
                if (got > 0) {
                    NSUInteger keep = MIN((NSUInteger)got, maxOutput - data.length);
                    if (keep) [data appendBytes:buf length:keep];
                    if (data.length >= maxOutput) { timedOut = YES; break; }
                    continue;
                }
                if (got == 0) eof = YES;
                else if (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) eof = YES;
                break;
            }
            if (timedOut) break;
        }
        if (!reaped) {
            pid_t w;
            do { w = waitpid(pid, &status, WNOHANG); } while (w < 0 && errno == EINTR);
            if (w == pid) { reaped = YES; statusValid = YES; }
            else if (w < 0 && errno == ECHILD) reaped = YES;
        }
        if (pr == 0 && reaped && eof) break;
    }
    if (!reaped || !eof || timedOut) {
        timedOut = timedOut || jm_monotonic_time() >= deadline;
        /* The process-group leader may have exited while a descendant owns pipe. */
        kill(-pid, SIGKILL);
        kill(pid, SIGKILL);
        if (!reaped) {
            pid_t w;
            do { w = waitpid(pid, &status, 0); } while (w < 0 && errno == EINTR);
            reaped = (w == pid || (w < 0 && errno == ECHILD));
            statusValid = (w == pid);
        }
    }
    close(fds[0]);
    NSString *out = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    NSInteger exitStatus = statusValid && WIFEXITED(status) ? WEXITSTATUS(status) :
                           (statusValid && WIFSIGNALED(status) ? 128 + WTERMSIG(status) : -1);
    return @{ @"out": out, @"status": @(exitStatus), @"timedOut": @(timedOut), @"statusValid": @(statusValid) };
}

+ (nullable NSDictionary *)runJSON:(NSArray<NSString *> *)args timeout:(NSTimeInterval)to {
    NSString *helper = [self helperPath];
    NSString *problem = [self helperProblem];
    if (problem.length) return @{ @"error": problem, @"_status": @(-1) };

    /* Always exec a fixed helper path with an argv vector; never invoke a shell. */
    NSMutableArray *direct = [NSMutableArray arrayWithObject:helper];
    [direct addObjectsFromArray:args];
    NSTimeInterval started = jm_monotonic_time();
    NSDictionary *r = jm_run_cmd(direct, to);
    /* A timeout is terminal: do not start a second full-length sudo attempt. */
    if ([r[@"timedOut"] boolValue])
        return @{ @"error": @"助手执行超时", @"timeout": @YES, @"_status": r[@"status"] ?: @(-1), @"_raw": r[@"out"] ?: @"" };

    BOOL denied = NO;
    if (r) {
        NSString *out = r[@"out"] ?: @"";
        NSInteger st = [r[@"status"] integerValue];
        denied = [out containsString:@"need root"] || [out containsString:@"Operation not permitted"] ||
                 (![out containsString:@"{"] && st != 0);
    } else {
        denied = YES;
    }

    if (denied) {
        NSArray *sudos = @[ @"/var/jb/usr/bin/sudo", @"/usr/bin/sudo" ];
        NSString *sudo = nil;
        for (NSString *candidate in sudos) {
            if ([[NSFileManager defaultManager] isExecutableFileAtPath:candidate]) { sudo = candidate; break; }
        }
        NSTimeInterval remaining = to - (jm_monotonic_time() - started);
        if (sudo && remaining > 0.01) {
            NSMutableArray *argv = [NSMutableArray arrayWithObjects:sudo, @"-n", helper, nil];
            [argv addObjectsFromArray:args];
            NSDictionary *r2 = jm_run_cmd(argv, remaining);
            if (r2) r = r2;
            if ([r[@"timedOut"] boolValue])
                return @{ @"error": @"助手执行超时", @"timeout": @YES, @"_status": r[@"status"] ?: @(-1), @"_raw": r[@"out"] ?: @"" };
        }
    }
    if (!r) return @{ @"error": @"启动失败", @"_status": @(-1) };
    NSString *out = r[@"out"] ?: @"";
    NSData *d = [out dataUsingEncoding:NSUTF8StringEncoding];
    id json = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if ([json isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *m = [json mutableCopy];
        m[@"_status"] = r[@"status"] ?: @(-1);
        m[@"_raw"] = out;
        return m;
    }
    return @{ @"_status": r[@"status"] ?: @(-1), @"_raw": out };
}
+ (BOOL)killPid:(int)pid {
    if (pid <= 1) return NO;
    NSDictionary *r = [self runJSON:@[ @"kill", @"--pid", [@(pid) stringValue] ] timeout:5];
    if ([r[@"ok"] boolValue]) return YES;
    /* 兜底：自身有权限时直杀 */
    return kill(pid, SIGKILL) == 0;
}
+ (BOOL)killBundleId:(NSString *)bundleId {
    if (!bundleId.length) return NO;
    NSDictionary *r = [self runJSON:@[ @"kill", @"--bundle", bundleId ] timeout:6];
    return [r[@"ok"] boolValue];
}

/* 结束进程会阻塞到助手返回（最长 5–6 秒），绝不能在主线程直接调用，
   否则用户一点「结束」整个界面就卡住。统一丢到独立串行队列，结果回主线程。 */
static dispatch_queue_t jm_kill_queue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t o;
    dispatch_once(&o, ^{
        q = dispatch_queue_create("com.jibo.monitor.kill", DISPATCH_QUEUE_SERIAL);
        dispatch_set_target_queue(q, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    });
    return q;
}

+ (void)killPid:(int)pid completion:(nullable void (^)(BOOL ok))completion {
    if (pid <= 1) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }
    dispatch_async(jm_kill_queue(), ^{
        BOOL ok = [self killPid:pid];
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
    });
}

+ (void)killBundleId:(NSString *)bundleId completion:(nullable void (^)(BOOL ok))completion {
    if (!bundleId.length) {
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
        return;
    }
    NSString *bid = [bundleId copy];
    dispatch_async(jm_kill_queue(), ^{
        BOOL ok = [self killBundleId:bid];
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(ok); });
    });
}
+ (NSArray<NSDictionary *> *)rootProcessList {
    NSDictionary *r = [self runJSON:@[ @"ps" ] timeout:8];
    NSArray *arr = r[@"procs"];
    return [arr isKindOfClass:[NSArray class]] ? arr : @[];
}
@end