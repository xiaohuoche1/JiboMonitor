#import <Foundation/Foundation.h>
#import "JMModel.h"
#import "JMAudit.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - 越狱路径
@interface JMPaths : NSObject
+ (NSString *)jbRoot;
+ (NSString *)path:(NSString *)rel;
+ (NSString *)dpkgStatusPath;
+ (NSString *)dpkgInfoDir;
+ (NSArray<NSString *> *)tweakSearchDirs;
@end

typedef NS_ENUM(NSInteger, JMSortKey) {
    JMSortCPU = 0, JMSortMem, JMSortNet, JMSortDisk, JMSortHeat, JMSortPower, JMSortName
};

@class JMCollector;
typedef void (^JMCollectorRefreshCompletion)(JMCollector *collector);
typedef void (^JMCollectorScanProgress)(NSString *stage, double progress);
typedef void (^JMCollectorScanCompletion)(JMScanReport * _Nullable report, BOOL cancelled);
typedef void (^JMCollectorKillCompletion)(BOOL success);

/* Cached snapshots and completions are main-thread-only. Never mutate returned models. */
@interface JMCollector : NSObject

@property (nonatomic, strong, readonly) JMSystemInfo *system;
@property (nonatomic, strong, readonly) NSArray<JMAppInfo *> *apps;
@property (nonatomic, strong, readonly) NSArray<JMTweakInfo *> *tweaks;
@property (nonatomic, strong, readonly) NSArray<JMProcInfo *> *procs;
@property (nonatomic, assign, readonly) NSTimeInterval lastRefresh;

+ (instancetype)shared;

- (void)refreshFastAsync:(nullable JMCollectorRefreshCompletion)completion;
- (void)refreshAllAsync:(nullable JMCollectorRefreshCompletion)completion;
- (void)scanAsyncWithProgress:(nullable JMCollectorScanProgress)progress
                   completion:(nullable JMCollectorScanCompletion)completion;
- (void)cancelScan;
- (void)killProcess:(int)pid completion:(nullable JMCollectorKillCompletion)completion;

/* Legacy entry points intentionally enqueue; they never collect synchronously. */
- (void)refreshAll;
- (void)refreshFast;

- (NSArray<JMAppInfo *> *)appsSortedBy:(JMSortKey)key ascending:(BOOL)asc;
- (NSArray<JMAppInfo *> *)searchApps:(NSString *)kw;
- (void)killProcess:(int)pid;
- (NSString *)exportSummaryText;

@end

NS_ASSUME_NONNULL_END