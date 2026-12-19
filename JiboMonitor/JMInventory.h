#import <Foundation/Foundation.h>
#import "JMModel.h"

/* Directory-size counts may be partial; check completeness before presenting as exact. */
FOUNDATION_EXPORT uint64_t JMDirectorySize(NSString *path);
FOUNDATION_EXPORT BOOL JMDirectorySizeIsComplete(NSString *path);

NS_ASSUME_NONNULL_BEGIN

@interface JMInventory : NSObject

/* 扫描所有已安装应用（含系统），合并进程占用 */
- (NSArray<JMAppInfo *> *)loadAppsWithProcs:(NSArray<JMProcInfo *> *)procs;

/* 读取 dpkg 数据库 + 磁盘实测，得到插件列表 */
- (NSArray<JMTweakInfo *> *)loadTweaks;

/* 崩溃日志条数 */
- (NSUInteger)crashCount;

@end

NS_ASSUME_NONNULL_END