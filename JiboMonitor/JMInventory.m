#import "JMInventory.h"
#import "JMCollector.h"
#import "JMAudit.h"
#import "JMTheme.h"
#include "../include/JMInventoryWalk.h"
#include <dlfcn.h>

/* Results are per path; partial results expire quickly and remain distinguishable. */
typedef struct { uint64_t nodes; uint64_t deadlineNS; } JMInventoryBudget;
static NSMutableDictionary<NSString *, NSDictionary *> *g_sizeCache;
static NSLock *g_sizeLock;
static dispatch_once_t g_sizeOnce;
static void jm_cache_init(void) { dispatch_once(&g_sizeOnce, ^{ g_sizeCache = [NSMutableDictionary new]; g_sizeLock = [NSLock new]; }); }
static void jm_store_size(NSString *path, uint64_t bytes, BOOL complete);

static uint64_t jm_walk_size(NSString *path, JMInventoryBudget *budget, BOOL *complete) {
    JMWalkResult r = {0}; r.complete = 1;
    r.max_nodes = budget ? budget->nodes : 4096;
    r.deadline_ns = budget ? budget->deadlineNS : jm_walk_now_ns() + 20000000ULL;
    r.max_depth = 12;
    struct stat root;
    if (lstat(path.fileSystemRepresentation, &root) || !S_ISDIR(root.st_mode)) {
        *complete = NO; return 0;
    }
    r.root_dev = root.st_dev;
    jm_walk_dir(path.fileSystemRepresentation, 0, &r);
    if (budget) budget->nodes = r.nodes >= budget->nodes ? 0 : budget->nodes - r.nodes;
    *complete = r.complete;
    return r.bytes;
}

uint64_t JMDirectorySize(NSString *path) {
    if (!path.length) return 0;
    jm_cache_init();
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    [g_sizeLock lock];
    NSDictionary *entry = g_sizeCache[path];
    BOOL fresh = entry && now - [entry[@"stamp"] doubleValue] < ([entry[@"complete"] boolValue] ? 120.0 : 3.0);
    uint64_t bytes = [entry[@"bytes"] unsignedLongLongValue];
    [g_sizeLock unlock];
    if (fresh) return bytes;
    BOOL complete = NO;
    bytes = jm_walk_size(path, NULL, &complete);
    [g_sizeLock lock];
    g_sizeCache[path] = @{ @"bytes": @(bytes), @"complete": @(complete), @"stamp": @(now) };
    [g_sizeLock unlock];
    return bytes;
}

/* Consumers must consult this before presenting a cached/scanned byte count as exact. */
BOOL JMDirectorySizeIsComplete(NSString *path) {
    if (!path.length) return NO;
    jm_cache_init();
    [g_sizeLock lock];
    NSDictionary *entry = g_sizeCache[path];
    BOOL ok = entry && [entry[@"complete"] boolValue] &&
        [NSDate timeIntervalSinceReferenceDate] - [entry[@"stamp"] doubleValue] < 120.0;
    [g_sizeLock unlock];
    return ok;
}

static uint64_t jm_inventory_size(NSString *path, JMInventoryBudget *budget) {
    jm_cache_init(); NSTimeInterval now=[NSDate timeIntervalSinceReferenceDate];
    [g_sizeLock lock]; NSDictionary *entry=g_sizeCache[path];
    BOOL fresh=entry && now-[entry[@"stamp"] doubleValue]<([entry[@"complete"] boolValue]?120.0:3.0);
    uint64_t bytes=[entry[@"bytes"] unsignedLongLongValue]; [g_sizeLock unlock];
    if (fresh) return bytes;
    BOOL complete=NO; bytes=jm_walk_size(path,budget,&complete); jm_store_size(path,bytes,complete); return bytes;
}

#pragma mark - LSApplicationProxy 运行时桥
@interface JMAppProxyBridge : NSObject
+ (NSArray *)allAppProxies;
@end

@implementation JMAppProxyBridge
+ (NSArray *)allAppProxies {
    Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
    if (!wsCls) {
        dlopen("/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_LAZY);
        wsCls = NSClassFromString(@"LSApplicationWorkspace");
    }
    if (!wsCls) return @[];
    SEL sel = NSSelectorFromString(@"defaultWorkspace");
    if (![wsCls respondsToSelector:sel]) return @[];
    id (*fn)(id, SEL) = (void *)[wsCls methodForSelector:sel];
    id ws = fn(wsCls, sel);
    if (!ws) return @[];
    SEL sel2 = NSSelectorFromString(@"allInstalledApplications");
    if (![ws respondsToSelector:sel2]) return @[];
    id (*fn2)(id, SEL) = (void *)[ws methodForSelector:sel2];
    id arr = fn2(ws, sel2);
    return [arr isKindOfClass:[NSArray class]] ? arr : @[];
}
@end

static id jm_proxy_get(id proxy, NSString *selName) {
    if (!proxy || ![proxy isKindOfClass:NSObject.class]) return nil;
    SEL sel = NSSelectorFromString(selName);
    if (![proxy respondsToSelector:sel]) return nil;
    IMP imp = [proxy methodForSelector:sel];
    id (*fn)(id, SEL) = (void *)imp;
    @try { id v = fn(proxy, sel); return (!v || [v isKindOfClass:NSString.class] || [v isKindOfClass:NSURL.class]) ? v : nil; }
    @catch (__unused NSException *e) { return nil; }
}


#pragma mark - 图标
static UIImage *jm_iconForBundle(NSString *bundlePath, NSString *bundleId) {
    if (!bundlePath.length) return nil;
    NSBundle *b = [NSBundle bundleWithPath:bundlePath];
    NSDictionary *info = b.infoDictionary;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSDictionary *primary = [info[@"CFBundleIcons"] isKindOfClass:NSDictionary.class] ? info[@"CFBundleIcons"][@"CFBundlePrimaryIcon"] : nil;
    NSArray *files = [primary[@"CFBundleIconFiles"] isKindOfClass:NSArray.class] ? primary[@"CFBundleIconFiles"] : nil;
    for (id f in [files reverseObjectEnumerator]) if ([f isKindOfClass:NSString.class]) [names addObject:f];
    NSString *iconName = [primary[@"CFBundleIconName"] isKindOfClass:NSString.class] ? primary[@"CFBundleIconName"] : nil;
    if (iconName) [names insertObject:iconName atIndex:0];
    if ([info[@"CFBundleIconFile"] isKindOfClass:NSString.class]) [names addObject:info[@"CFBundleIconFile"]];
    for (NSString *n in names) for (NSString *suffix in @[@"@3x", @"@2x", @""]) for (NSString *ext in @[@"png", @"PNG"]) {
        UIImage *img = [UIImage imageWithContentsOfFile:[bundlePath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@%@.%@", n, suffix, ext]]];
        if (img) return img;
    }
    /* Avoid enumerating or decoding arbitrary large image sets: examine only a fixed number of names. */
    NSArray *list = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:bundlePath error:nil];
    NSUInteger examined = 0;
    for (NSString *f in list) {
        if (++examined > 128) break;
        NSString *lf = f.lowercaseString;
        if (![lf containsString:@"icon"] || ![lf hasSuffix:@"png"]) continue;
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:[bundlePath stringByAppendingPathComponent:f] error:nil];
        if ([attrs[NSFileSize] unsignedLongLongValue] > 8 * 1024 * 1024) continue;
        UIImage *img = [UIImage imageWithContentsOfFile:[bundlePath stringByAppendingPathComponent:f]];
        if (img) return img;
    }
    Class cls = NSClassFromString(@"UIImage"); SEL sel = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
    if ([cls respondsToSelector:sel]) { id (*fn)(id,SEL,NSString*,int,double)=(void*)[cls methodForSelector:sel]; @try { id img=fn(cls,sel,bundleId,2,2.0); if ([img isKindOfClass:UIImage.class]) return img; } @catch (__unused NSException *e) {} }
    return nil;
}

/* 图标只读一次、只缩一次：列表滚动时不再重复解码原图 */
static UIImage *jm_cachedIcon(NSString *bundlePath, NSString *bundleId) {
    static NSCache *cache; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; cache.countLimit = 512; });
    UIImage *hit = bundleId.length ? [cache objectForKey:bundleId] : nil;
    if (hit) return hit;
    UIImage *img = JMThumbnailImage(jm_iconForBundle(bundlePath, bundleId), 132);
    if (img && bundleId.length) [cache setObject:img forKey:bundleId];
    return img;
}

#pragma mark - Inventory
@implementation JMInventory
- (NSArray<JMAppInfo *> *)loadAppsWithProcs:(NSArray<JMProcInfo *> *)procs {
    NSMutableArray *out = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set]; NSFileManager *fm = NSFileManager.defaultManager;
    /* One wall-clock and node budget shared by every app bundle/data directory. */
    JMInventoryBudget budget = { .nodes = 12000, .deadlineNS = jm_walk_now_ns() + 150000000ULL };
    NSArray *proxies = [JMAppProxyBridge allAppProxies];
    for (id p in proxies) @autoreleasepool {
        NSString *bid = jm_proxy_get(p, @"bundleIdentifier");
        if (![bid isKindOfClass:NSString.class] || !bid.length || [seen containsObject:bid]) continue;
        id u = jm_proxy_get(p, @"bundleURL"); NSString *bpath = [u isKindOfClass:NSURL.class] ? [u path] : nil;
        if (!bpath.length || ![fm fileExistsAtPath:bpath]) continue;
        JMAppInfo *a = [JMAppInfo new]; a.bundleId=bid; a.bundlePath=bpath;
        NSString *name=jm_proxy_get(p,@"localizedName"); if (!name.length) name=[NSBundle bundleWithPath:bpath].infoDictionary[@"CFBundleDisplayName"];
        if (!name.length) name=bpath.lastPathComponent.stringByDeletingPathExtension; a.displayName=name;
        NSString *ver=jm_proxy_get(p,@"shortVersionString"); a.version=ver.length?ver:@"";
        id du=jm_proxy_get(p,@"dataContainerURL"); if ([du isKindOfClass:NSURL.class]) a.dataPath=[du path];
        NSString *type=jm_proxy_get(p,@"applicationType"); a.isSystem=[type isEqualToString:@"System"] || [bpath hasPrefix:@"/System/"];
        a.bundleSize=jm_inventory_size(bpath,&budget);
        if (a.dataPath.length) a.dataSize=jm_inventory_size(a.dataPath,&budget);
        a.icon=jm_cachedIcon(bpath,bid);
        NSString *exe=bpath.lastPathComponent.stringByDeletingPathExtension;
        for (JMProcInfo *q in procs) { if (!q.path.length) continue; if ([q.path hasPrefix:bpath] || [q.path containsString:[NSString stringWithFormat:@"/%@.app/",exe]]) { a.pid=q.pid;a.isRunning=YES;a.proc=q;break; } }
        [seen addObject:bid]; [out addObject:a];
    }
    for (NSString *dir in @[@"/Applications", [JMPaths path:@"/Applications"]]) @autoreleasepool {
        NSArray *items=[fm contentsOfDirectoryAtPath:dir error:nil]; NSUInteger scanned=0;
        for (NSString *it in items) @autoreleasepool {
            if (++scanned > 512) break;
            if (![it hasSuffix:@".app"]) continue;
            NSString *bp=[dir stringByAppendingPathComponent:it]; NSDictionary *info=[NSBundle bundleWithPath:bp].infoDictionary;
            NSString *bid=[info[@"CFBundleIdentifier"] isKindOfClass:NSString.class]?info[@"CFBundleIdentifier"]:nil;
            if (!bid.length || [seen containsObject:bid]) continue; [seen addObject:bid];
            JMAppInfo *a=[JMAppInfo new]; a.bundleId=bid;a.bundlePath=bp;
            a.displayName=info[@"CFBundleDisplayName"]?:info[@"CFBundleName"]?:it.stringByDeletingPathExtension;
            a.version=info[@"CFBundleShortVersionString"]?:@"";a.isSystem=[bp hasPrefix:@"/System/"];
            a.bundleSize=jm_inventory_size(bp,&budget);
            a.icon=jm_cachedIcon(bp,bid);
            NSString *exe=it.stringByDeletingPathExtension; for (JMProcInfo *q in procs) if ([q.path containsString:[NSString stringWithFormat:@"/%@.app/",exe]]) { a.pid=q.pid;a.isRunning=YES;a.proc=q;break; }
            [out addObject:a];
        }
    }
    return out;
}

static NSDictionary *jm_parseStanzas(NSString *text) {
    NSMutableDictionary *map=[NSMutableDictionary new];
    for (NSString *blk in [text componentsSeparatedByString:@"\n\n"]) {
        if (blk.length<8) continue; NSMutableDictionary *d=[NSMutableDictionary new]; NSString *lastKey=nil;
        for (NSString *line in [blk componentsSeparatedByString:@"\n"]) {
            if (!line.length) continue;
            if ([line hasPrefix:@" "]) { if(lastKey)d[lastKey]=[d[lastKey] stringByAppendingFormat:@"\n%@",[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]]; continue; }
            NSRange c=[line rangeOfString:@":"]; if(c.location==NSNotFound)continue; NSString *k=[line substringToIndex:c.location]; d[k]=[[line substringFromIndex:c.location+1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];lastKey=k;
        }
        NSString *pid=d[@"Package"];if(pid.length)map[pid]=d;
    } return map;
}
- (NSArray<JMTweakInfo *> *)loadTweaks {
    NSMutableArray *out=[NSMutableArray array]; NSString *text=[NSString stringWithContentsOfFile:[JMPaths dpkgStatusPath] encoding:NSUTF8StringEncoding error:nil];
    NSDictionary *stanzas=text.length?jm_parseStanzas(text):@{}; NSString *infoDir=[JMPaths dpkgInfoDir]; NSFileManager *fm=NSFileManager.defaultManager;
    for (NSString *pid in stanzas) @autoreleasepool {
        NSDictionary *d=stanzas[pid]; NSString *section=d[@"Section"]?:@""; if([section containsString:@"System"]||[section containsString:@"admin"])continue;
        NSString *lp=[[infoDir stringByAppendingPathComponent:pid]stringByAppendingPathExtension:@"list"];
        NSMutableArray *dylibs=[NSMutableArray array]; for(NSString *line in [[NSString stringWithContentsOfFile:lp encoding:NSUTF8StringEncoding error:nil] componentsSeparatedByString:@"\n"]) if([line hasSuffix:@".dylib"])[dylibs addObject:line];
        if(!dylibs.count&&![section containsString:@"Tweaks"]&&![section containsString:@"MobileSubstrate"])continue;
        JMTweakInfo *t=[JMTweakInfo new];t.packageId=pid;t.name=[d[@"Name"] length]?d[@"Name"]:pid;t.version=d[@"Version"]?:@"";t.author=d[@"Author"]?:d[@"Maintainer"]?:@"";t.section=section;t.desc=d[@"Description"]?:@"";t.installedSize=(uint64_t)[d[@"Installed-Size"] longLongValue]*1024;
        uint64_t sum=0;for(NSString *dl in dylibs){NSString *full=[fm fileExistsAtPath:dl]?dl:[JMPaths path:dl];NSDictionary *at=[fm attributesOfItemAtPath:full error:nil];if(at){sum+=[at[NSFileSize] unsignedLongLongValue];if(!t.dylibPath)t.dylibPath=full;}}t.dylibSize=sum;
        NSString *base=[[dylibs.firstObject lastPathComponent]stringByDeletingPathExtension];if(base.length)for(NSString *dir in [JMPaths tweakSearchDirs]){NSString *pp=[[dir stringByAppendingPathComponent:base]stringByAppendingPathExtension:@"plist"];NSDictionary *pl=[NSDictionary dictionaryWithContentsOfFile:pp];NSDictionary *f=pl[@"Filter"];if([f isKindOfClass:NSDictionary.class]){NSArray *bundles=f[@"Bundles"];if([bundles isKindOfClass:NSArray.class])t.filterDesc=[bundles componentsJoinedByString:@", "];break;}}
        [out addObject:t];
    }
    NSMutableSet *known=[NSMutableSet set];for(JMTweakInfo *t in out)if(t.dylibPath)[known addObject:t.dylibPath.lastPathComponent];
    for(NSString *dir in [JMPaths tweakSearchDirs]) @autoreleasepool { NSUInteger n=0;for(NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]){if(++n>1024)break;if(![f hasSuffix:@".dylib"]||[known containsObject:f])continue;[known addObject:f];NSString *full=[dir stringByAppendingPathComponent:f];JMTweakInfo *t=[JMTweakInfo new];t.packageId=[NSString stringWithFormat:@"local.%@",f.stringByDeletingPathExtension];t.name=f;t.version=@"本地";t.author=@"未登记";t.section=@"未登记 dylib";t.desc=@"磁盘存在但不在 dpkg 数据库中（手工放置或残留）";t.dylibPath=full;t.dylibSize=[[fm attributesOfItemAtPath:full error:nil][NSFileSize] unsignedLongLongValue];t.installedSize=t.dylibSize;[out addObject:t];}}
    return [out sortedArrayUsingComparator:^NSComparisonResult(JMTweakInfo*a,JMTweakInfo*b){if(a.dylibSize!=b.dylibSize)return a.dylibSize>b.dylibSize?NSOrderedAscending:NSOrderedDescending;return[a.name localizedCompare:b.name];}];
}
- (NSUInteger)crashCount { NSFileManager *fm=NSFileManager.defaultManager;NSUInteger n=0;for(NSString*d in @[@"/var/mobile/Library/Logs/CrashReporter",@"/var/jb/Library/Logs/CrashReporter"])for(NSString*f in [fm contentsOfDirectoryAtPath:d error:nil])if([f hasSuffix:@".ips"]||[f hasSuffix:@".crash"])n++;return n; }
@end

static void jm_store_size(NSString *path, uint64_t bytes, BOOL complete) {
    jm_cache_init();
    [g_sizeLock lock];g_sizeCache[path]=@{@"bytes":@(bytes),@"complete":@(complete),@"stamp":@([NSDate timeIntervalSinceReferenceDate])};[g_sizeLock unlock];
}
