#import <Foundation/Foundation.h>
#import "JMModel.h"

NS_ASSUME_NONNULL_BEGIN

/* 全局路径解析：rootful / rootless / roothide 自适应 */
@interface JMPaths : NSObject
+ (NSString *)jbRoot;                 // "" 或 "/var/jb" 或 "/private/preboot/xxx/jb-xxx"
+ (NSString *)path:(NSString *)rel;   // 相对越狱根
+ (NSString *)dpkgStatusPath;
+ (NSString *)dpkgInfoDir;
+ (NSArray<NSString *> *)tweakSearchDirs;
@end

typedef NS_ENUM(NSInteger, JMSortKey) {
    JMSortCPU = 0, JMSortMem, JMSortNet, JMSortDisk, JMSortHeat, JMSortPower, JMSortName
};

@interface JMCollector : NSObject

@property (nonatomic, strong, readonly) JMSystemInfo *system;
@property (nonatomic, strong, readonly) NSArray<JMAppInfo *> *apps;
@property (nonatomic, strong, readonly) NSArray<JMTweakInfo *> *tweaks;
@property (nonatomic, strong, readonly) NSArray<JMProcInfo *> *procs;
@property (nonatomic, assign) NSTimeInterval lastRefresh;

+ (instancetype)shared;

- (void)refreshAll;      // 全量刷新（较慢，1–3s）
- (void)refreshFast;     // 只刷 CPU/内存/网络（约 0.3s，用于定时轮询）
- (BOOL)isJailbroken;

- (NSArray<JMAppInfo *> *)appsSortedBy:(JMSortKey)key ascending:(BOOL)asc;
- (NSArray<JMAppInfo *> *)searchApps:(NSString *)kw;
- (void)killProcess:(int)pid;
- (NSString *)exportSummaryText;

@end

NS_ASSUME_NONNULL_END