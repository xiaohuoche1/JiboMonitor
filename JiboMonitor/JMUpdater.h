#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

/* 版本检查：读软件源 Packages 索引，比对本机 CFBundleShortVersionString。
   启动时静默查一次（有新版才弹窗、同一版本一天只弹一次），
   更多页「检查更新」可手动触发，无论有没有新版都给结果。 */
@interface JMUpdater : NSObject

+ (void)checkSilently;
+ (void)checkNowFrom:(UIViewController *)host;

@end
