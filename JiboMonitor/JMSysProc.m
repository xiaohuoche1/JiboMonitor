#import "JMSysProc.h"

@implementation JMSysProcInfo
@end

static void JMPut(NSMutableDictionary *map, NSString *name, NSString *cn,
                  NSString *purpose, JMCleanLevel lv, NSString *advice) {
    JMSysProcInfo *i = [JMSysProcInfo new];
    i.name = name;
    i.cnName = cn;
    i.purpose = purpose;
    i.level = lv;
    i.advice = advice;
    switch (lv) {
        case JMCleanNever:
            i.cleanHint = @"不能清理 · 系统核心，杀掉会被 launchd 立刻拉起";
            break;
        case JMCleanCaution:
            i.cleanHint = @"谨慎 · 关掉相关功能可减负，别直接杀";
            break;
        case JMCleanSafe:
            i.cleanHint = @"可以清理 · 结束后系统会自动恢复";
            break;
        default:
            i.cleanHint = @"可结束 · 第三方进程，可能被重新拉起";
            break;
    }
    map[name.lowercaseString] = i;
}

static NSDictionary<NSString *, JMSysProcInfo *> *JMScopeTable(void) {
    static NSDictionary *table; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithCapacity:64];

        /* ---- 系统核心：不能清 ---- */
        JMPut(m, @"launchd", @"进程总管", @"启动并守护所有系统进程", JMCleanNever, @"它是所有进程的父进程，没有可操作空间");
        JMPut(m, @"healthd", @"健康数据守护", @"读写步数、心率、睡眠等健康数据", JMCleanNever, @"结束会中断健康记录写入，健康 App 数据会断档");
        JMPut(m, @"bluetoothd", @"蓝牙协议栈", @"蓝牙连接与设备通信", JMCleanNever, @"杀一次蓝牙就断一次，耳机/手表全部掉线");
        JMPut(m, @"dasd", @"后台任务调度", @"决定后台任务何时运行，是省电核心", JMCleanNever, @"杀掉后系统会重新排队执行，反而更费电");
        JMPut(m, @"lsd", @"应用注册表", @"管理 App 注册、默认打开方式与 URL 跳转", JMCleanNever, @"杀掉会出现「无法打开应用」");
        JMPut(m, @"powerd", @"电源管理", @"锁屏、睡眠唤醒与功耗策略", JMCleanNever, @"涉及睡眠唤醒，动它容易睡死");
        JMPut(m, @"thermalmonitord", @"温度监控", @"温度采样与过热降频保护", JMCleanNever, @"停了就没有过热保护，有硬件风险");
        JMPut(m, @"backboardd", @"触摸与合成", @"处理触摸事件和画面合成", JMCleanNever, @"杀掉等于瞬间黑屏重启");
        JMPut(m, @"SpringBoard", @"桌面", @"主屏幕、状态栏、后台卡片", JMCleanNever, @"杀掉会注销重登桌面");
        JMPut(m, @"configd", @"网络配置", @"网络状态与配置变更", JMCleanNever, @"会短暂断网并自动恢复，没有收益");
        JMPut(m, @"wifid", @"无线网络", @"WiFi 连接与漫游管理", JMCleanNever, @"WiFi 会断开并重连");
        JMPut(m, @"locationd", @"定位服务", @"核心定位与地理围栏", JMCleanNever, @"会破坏定位、查找与紧急呼叫定位");
        JMPut(m, @"mediaserverd", @"音视频管道", @"音频播放与摄像头数据流", JMCleanNever, @"正在播放/录像时会直接中断");
        JMPut(m, @"notifyd", @"通知总线", @"系统内进程间通知分发", JMCleanNever, @"底层消息总线，杀掉会连带异常");
        JMPut(m, @"cfprefsd", @"偏好设置服务", @"统一管理各 App 的偏好读写", JMCleanNever, @"设置可能回档或写丢失");
        JMPut(m, @"securityd", @"安全服务", @"钥匙串与权限校验", JMCleanNever, @"会导致钥匙串/授权异常");
        JMPut(m, @"keybagd", @"密钥服务", @"设备密钥解锁与保护", JMCleanNever, @"影响数据保护，不能动");
        JMPut(m, @"watchdogd", @"看门狗", @"监控卡死进程并强制重启", JMCleanNever, @"停掉会失去卡死自恢复能力");
        JMPut(m, @"distnoted", @"分布式通知", @"跨进程通知转发", JMCleanNever, @"杀掉会有一批 App 收不到状态变化");
        JMPut(m, @"syslogd", @"系统日志", @"系统日志落盘", JMCleanNever, @"排障要用，占不了多少资源");
        JMPut(m, @"logd", @"日志服务", @"统一日志收集", JMCleanNever, @"同上，属基础设施");
        JMPut(m, @"UserEventAgent", @"用户事件代理", @"插件式系统事件处理", JMCleanNever, @"大量系统事件依赖它分发");
        JMPut(m, @"apsd", @"推送服务", @"维持 Apple 推送长连接", JMCleanNever, @"杀掉会收不到推送，直到重连");
        JMPut(m, @"assetsd", @"照片资源库", @"照片/相册资源的读写与索引", JMCleanNever, @"照片 App 会白屏或卡住");
        JMPut(m, @"nehelper", @"网络扩展", @"VPN、代理与防火墙的后台助手", JMCleanNever, @"会影响 VPN/代理链路");

        /* ---- 系统服务：可以关功能减负 ---- */
        JMPut(m, @"rapportd", @"设备互联", @"接力、隔空投送、通用剪贴板的近场发现", JMCleanCaution, @"不用接力/隔空投送时，可在设置里关掉对应开关");
        JMPut(m, @"duetexpertd", @"行为预测", @"Siri 建议、App 预测与后台任务排程", JMCleanCaution, @"关闭「Siri 建议」可减负；结束会重新学习，更耗电");
        JMPut(m, @"coreduetd", @"使用习惯库", @"给 Siri 建议、智能提醒提供行为数据", JMCleanCaution, @"不建议结束，属常驻学习型服务");
        JMPut(m, @"routined", @"位置习惯学习", @"学习重要地点与日常路线", JMCleanCaution, @"不需要「重要地点」时可在定位设置里关闭");
        JMPut(m, @"sharingd", @"共享服务", @"隔空投送、接力、共享剪贴板", JMCleanCaution, @"关闭隔空投送接收可降低活跃度");
        JMPut(m, @"CMFSyncAgent", @"健身数据同步", @"运动与健身记录同步到健康/iCloud", JMCleanCaution, @"停用会让锻炼记录延迟同步");
        JMPut(m, @"cloudd", @"iCloud 同步", @"云盘与云备份同步", JMCleanCaution, @"备份期间高占用属正常，可暂停 iCloud 备份");
        JMPut(m, @"bird", @"iCloud 文件", @"文档与桌面同步", JMCleanCaution, @"同步完成后会自己安静下来");
        JMPut(m, @"nsurlsessiond", @"后台下载", @"后台传输任务调度", JMCleanCaution, @"正在下载大文件时占用高属正常");
        JMPut(m, @"photolibraryd", @"照片分析", @"人脸、场景识别与照片索引", JMCleanCaution, @"刚导入大量照片时高占用正常，等它跑完");
        JMPut(m, @"mobileassetd", @"系统资源下载", @"语言包、词典、字体等资源下发", JMCleanCaution, @"下载完成后自动降下来");
        JMPut(m, @"aggregated", @"使用统计", @"汇总电池与使用时长统计", JMCleanCaution, @"可关闭「共享 iPhone 分析」减少上报");
        JMPut(m, @"itunesstored", @"商店下载", @"App Store 下载与更新", JMCleanCaution, @"更新队列跑完自然安静");
        JMPut(m, @"storeaccountd", @"商店账户", @"Apple ID 账户与购买校验", JMCleanCaution, @"登出商店账户可减少活动");
        JMPut(m, @"identityservicesd", @"身份服务", @"iMessage/FaceTime 账号与注册", JMCleanCaution, @"不用 iMessage 时可注销");
        JMPut(m, @"IMDPersistenceAgent", @"消息落库", @"iMessage 消息写库与索引", JMCleanCaution, @"消息量大时占用高属正常");
        JMPut(m, @"mDNSResponder", @"局域网发现", @"Bonjour 与局域网设备发现", JMCleanCaution, @"关闭「本地网络」权限可减少广播");
        JMPut(m, @"ReportCrash", @"崩溃收集", @"生成崩溃日志", JMCleanCaution, @"频繁崩溃说明别的进程有问题，先看崩溃日志");
        JMPut(m, @"dropbear", @"SSH 服务", @"越狱环境的 SSH 登录", JMCleanCaution, @"不用 SSH 时可以在设置里关掉，别一直开着");

        table = [m copy];
    });
    return table;
}

@implementation JMSysProcTable

+ (JMSysProcInfo *)infoForName:(NSString *)name {
    if (![name isKindOfClass:[NSString class]] || name.length == 0) return nil;
    NSString *key = name.lowercaseString;
    JMSysProcInfo *hit = JMScopeTable()[key];
    if (hit) return hit;
    /* 有的进程名带路径或后缀，取最后一段再试一次 */
    NSString *base = [key lastPathComponent];
    if (![base isEqualToString:key]) return JMScopeTable()[base];
    return nil;
}

+ (NSUInteger)knownCount { return JMScopeTable().count; }

@end
