#import "JMUpdater.h"
#import "JMTheme.h"

static NSString *const JMIndexURL = @"https://xiaohuoche1.github.io/jibo-repo/Packages";
static NSString *const JMRepoURL = @"https://xiaohuoche1.github.io/jibo-repo/";
static NSString *const JMPackageID = @"com.jibo.monitor";
static NSString *const JMLastCheckKey = @"jm.update.lastcheck";   /* 上次检查时间戳 */
static NSString *const JMPromptKey = @"jm.update.prompted";       /* 已弹过的新版本号 */
static NSString *const JMPromptTimeKey = @"jm.update.prompttime";

static const NSTimeInterval JMCheckInterval = 12 * 3600;  /* 静默检查间隔 */
static const NSTimeInterval JMPromptInterval = 24 * 3600; /* 同一版本再次提醒间隔 */

@implementation JMUpdater

#pragma mark - 版本比较

+ (NSInteger)weightOfVersion:(NSString *)v {
    /* 取数字段做权重：1.10.0 > 1.9.0，-beta 之类后缀按主版本比即可 */
    NSArray *parts = [v componentsSeparatedByCharactersInSet:
        [[NSCharacterSet decimalDigitCharacterSet] invertedSet]];
    NSInteger w = 0;
    int i = 0;
    for (NSString *p in parts) {
        if (p.length == 0) continue;
        w = w * 1000 + p.integerValue;
        if (++i >= 3) break;
    }
    return w;
}

+ (BOOL)version:(NSString *)a isNewerThan:(NSString *)b {
    return a.length && b.length && [self weightOfVersion:a] > [self weightOfVersion:b];
}

+ (NSString *)currentVersion {
    return [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0";
}

#pragma mark - 解析索引

/* Packages 是纯文本，每个段落是一段 control；只挑 com.jibo.monitor 的段落 */
+ (void)parseIndex:(NSString *)text
            latest:(NSString **)outVersion
              note:(NSString **)outNote {
    NSString *best = nil;
    NSString *bestNote = @"";
    for (NSString *stanza in [text componentsSeparatedByString:@"\n\n"]) {
        NSMutableArray *lines = [[stanza componentsSeparatedByString:@"\n"] mutableCopy];
        NSString *pkg = nil, *ver = nil;
        NSMutableArray *log = [NSMutableArray array];
        BOOL inDesc = NO;
        for (NSString *raw in lines) {
            if ([raw hasPrefix:@" "] || [raw hasPrefix:@"\t"]) {
                if (inDesc) {
                    NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    if (t.length && log.count < 4) [log addObject:t];
                }
                continue;
            }
            inDesc = NO;
            NSRange colon = [raw rangeOfString:@":"];
            if (colon.location == NSNotFound) continue;
            NSString *key = [raw substringToIndex:colon.location];
            NSString *val = [raw substringFromIndex:colon.location + 1];
            if ([key isEqualToString:@"Package"]) pkg = [val stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceCharacterSet]];
            else if ([key isEqualToString:@"Version"]) ver = [val stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceCharacterSet]];
            else if ([key isEqualToString:@"Description"]) inDesc = YES;
        }
        if (![pkg isEqualToString:JMPackageID] || !ver.length) continue;
        if (!best || [self weightOfVersion:ver] > [self weightOfVersion:best]) {
            best = ver;
            bestNote = [log componentsJoinedByString:@"\n"];
        }
    }
    if (outVersion) *outVersion = best;
    if (outNote) *outNote = bestNote;
}

#pragma mark - 拉取

+ (void)fetch:(void (^)(NSString *version, NSString *note, NSString *error))done {
    NSURL *url = [NSURL URLWithString:JMIndexURL];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 8;
    req.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];
    [[session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSString *text = data.length ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
        NSString *ver = nil, *note = @"";
        if (text.length) [self parseIndex:text latest:&ver note:&note];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ver.length) {
                done(nil, nil, err.localizedDescription.length ? err.localizedDescription : @"读不到软件源索引");
                return;
            }
            done(ver, note, nil);
        });
        [session finishTasksAndInvalidate];
    }] resume];
}

#pragma mark - 弹窗

+ (UIViewController *)topController {
    UIWindow *win = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isKeyWindow) { win = w; break; }
    }
    if (!win) win = [UIApplication sharedApplication].windows.firstObject;
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    if ([vc isKindOfClass:[UITabBarController class]]) {
        UIViewController *sel = ((UITabBarController *)vc).selectedViewController;
        if ([sel isKindOfClass:[UINavigationController class]])
            return ((UINavigationController *)sel).topViewController;
        return sel ?: vc;
    }
    if ([vc isKindOfClass:[UINavigationController class]])
        return ((UINavigationController *)vc).topViewController;
    return vc;
}

+ (void)openRepo {
    NSURL *sileo = [NSURL URLWithString:[@"sileo://source/" stringByAppendingString:JMRepoURL]];
    NSURL *web = [NSURL URLWithString:JMRepoURL];
    UIApplication *app = [UIApplication sharedApplication];
    [app openURL:sileo options:@{} completionHandler:^(BOOL ok) {
        if (!ok) [app openURL:web options:@{} completionHandler:nil];
    }];
}

+ (void)presentVersion:(NSString *)latest
                  note:(NSString *)note
                 error:(NSString *)error
                manual:(BOOL)manual {
    UIViewController *host = [self topController];
    if (!host) return;
    NSString *cur = [self currentVersion];

    NSString *title = nil, *msg = nil;
    BOOL hasNew = [self version:latest isNewerThan:cur];
    if (error.length) {
        title = @"检查更新失败";
        msg = [NSString stringWithFormat:@"当前版本 %@\n%@", cur, error];
    } else if (hasNew) {
        title = [NSString stringWithFormat:@"发现新版本 %@", latest];
        msg = [NSString stringWithFormat:@"当前版本 %@\n\n%@", cur,
               note.length ? note : @"软件源里已有更新，去 Sileo 里升级即可。"];
    } else {
        title = @"已是最新版本";
        msg = [NSString stringWithFormat:@"当前 %@，源内 %@。", cur, latest.length ? latest : cur];
    }
    if (!manual && !hasNew) return;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:msg preferredStyle:UIAlertControllerStyleAlert];
    if (hasNew) {
        [alert addAction:[UIAlertAction actionWithTitle:@"去更新" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *a) { [self openRepo]; }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"稍后" style:UIAlertActionStyleCancel handler:nil]];
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        [d setObject:latest forKey:JMPromptKey];
        [d setDouble:[[NSDate date] timeIntervalSince1970] forKey:JMPromptTimeKey];
    } else {
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    }
    [host presentViewController:alert animated:YES completion:nil];
}

#pragma mark - 对外

+ (void)checkSilently {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSTimeInterval last = [d doubleForKey:JMLastCheckKey];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (last > 0 && now - last < JMCheckInterval) return;
    [d setDouble:now forKey:JMLastCheckKey];

    [self fetch:^(NSString *version, NSString *note, NSString *error) {
        if (!version.length) return;  /* 静默检查失败不打扰 */
        NSString *cur = [self currentVersion];
        if (![self version:version isNewerThan:cur]) return;
        NSString *prompted = [[NSUserDefaults standardUserDefaults] objectForKey:JMPromptKey];
        NSTimeInterval pt = [[NSUserDefaults standardUserDefaults] doubleForKey:JMPromptTimeKey];
        if ([prompted isEqualToString:version] &&
            [[NSDate date] timeIntervalSince1970] - pt < JMPromptInterval) return;
        [self presentVersion:version note:note error:nil manual:NO];
    }];
}

+ (void)checkNowFrom:(UIViewController *)host {
    [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970]
                                              forKey:JMLastCheckKey];
    [self fetch:^(NSString *version, NSString *note, NSString *error) {
        [self presentVersion:version note:note error:error manual:YES];
    }];
}

@end
