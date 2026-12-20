#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/* 系统进程的清理结论：越往下越安全 */
typedef NS_ENUM(NSInteger, JMCleanLevel) {
    JMCleanNever = 0,    /* 系统核心：不能清 */
    JMCleanCaution,      /* 系统服务：可以关功能减负，别直接杀 */
    JMCleanSafe,         /* 缓存/同步类：结束会自动恢复 */
    JMCleanThirdParty,   /* 第三方应用/未知进程 */
};

@interface JMSysProcInfo : NSObject
@property (nonatomic, copy) NSString *name;      /* healthd */
@property (nonatomic, copy) NSString *cnName;    /* 健康数据守护 */
@property (nonatomic, copy) NSString *purpose;   /* 一句话作用 */
@property (nonatomic, copy) NSString *cleanHint; /* 能不能清 + 后果 */
@property (nonatomic, copy) NSString *advice;    /* 具体怎么减负 */
@property (nonatomic, assign) JMCleanLevel level;
@end

@interface JMSysProcTable : NSObject
/* 命中系统守护进程表返回条目，未知进程返回 nil */
+ (nullable JMSysProcInfo *)infoForName:(NSString *_Nullable)name;
+ (NSUInteger)knownCount;
@end

NS_ASSUME_NONNULL_END
