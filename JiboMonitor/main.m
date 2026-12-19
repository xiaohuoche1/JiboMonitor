#import <UIKit/UIKit.h>
#import "JMScreens.h"
#import "JMCollector.h"
#import "JMAudit.h"

@interface JMAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation JMAppDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [JMTheme bg];

    JMRootTBC *root = [JMRootTBC new];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];

    /* 先在主线程把采集器建出来（init 只做内存分配），再交给后台队列采数据。
       采集过程会 fork 助手、遍历应用目录，绝不能占用主线程。 */
    JMCollector *collector = [JMCollector shared];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [collector refreshAllAsync:nil];
    });
    return YES;
}

- (void)applicationDidReceiveMemoryWarning:(UIApplication *)application {
    /* 清掉体积缓存，避免占用 */
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([JMAppDelegate class]));
    }
}