#import <UIKit/UIKit.h>
#import "JMModel.h"

NS_ASSUME_NONNULL_BEGIN

@interface JMTheme : NSObject
+ (UIColor *)bg;
+ (UIColor *)card;
+ (UIColor *)cardAlt;
+ (UIColor *)text;
+ (UIColor *)sub;
+ (UIColor *)accent;      // 青
+ (UIColor *)heat;        // 橙红
+ (UIColor *)mem;         // 蓝
+ (UIColor *)disk;        // 绿
+ (UIColor *)net;         // 紫
+ (UIColor *)battery;     // 黄
+ (UIColor *)danger;
+ (UIColor *)ok;
+ (UIColor *)colorForPercent:(double)p;   // 0..100 → 绿/黄/橙红
+ (UIFont *)font:(CGFloat)size weight:(UIFontWeight)w;
@end

/* 环形进度卡片视图 */
@interface JMRingView : UIView
@property (nonatomic, assign) double progress;      // 0..1
@property (nonatomic, strong) UIColor *ringColor;
@property (nonatomic, strong) NSString *centerTitle;
@property (nonatomic, strong) NSString *centerSub;
@property (nonatomic, assign) CGFloat lineWidth;
@end

/* 横向占比条 */
@interface JMBarView : UIView
@property (nonatomic, assign) double progress;
@property (nonatomic, strong) UIColor *barColor;
@property (nonatomic, assign) CGFloat barHeight;
@end

/* 指标小卡统一高度：图标行 26 + 数值 28 + 注释 13 + 进度条 5 + 上下留白，96 会挤到重叠 */
#define JM_STAT_TILE_HEIGHT 112.0

/* 指标小卡 */
@interface JMStatTile : UIControl
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UILabel *unitLabel;
@property (nonatomic, strong) UILabel *noteLabel;
@property (nonatomic, strong) UIView *iconBox;
@property (nonatomic, strong) UILabel *iconLabel;
@property (nonatomic, strong) JMBarView *bar;
- (void)configureTitle:(NSString *)t icon:(NSString *)glyph color:(UIColor *)c;
/* 换成液态玻璃底（概览页用），tint 决定玻璃里的那层色晕 */
- (void)enableGlassWithTint:(nullable UIColor *)tint;
- (void)setValue:(NSString *)v unit:(NSString *)u note:(NSString *)n progress:(double)p;
@end

/* 通用卡片容器 */
@interface JMCardView : UIView
@property (nonatomic, strong) UILabel *headerLabel;
@property (nonatomic, strong) UIView *content;
@end

/* 工具 */
@interface JMFormat : NSObject
+ (NSString *)bytes:(uint64_t)b;
+ (NSString *)bytesShort:(uint64_t)b;
+ (NSString *)rate:(uint64_t)bps;
+ (NSString *)percent:(double)p;
+ (NSString *)duration:(NSTimeInterval)s;
+ (NSString *)timeAgo:(NSTimeInterval)ts;
/* 为插件生成美化图标（按包名哈希取渐变+字形） */
+ (UIImage *)glyphIconForText:(NSString *)text color:(UIColor *)color size:(CGFloat)size;
+ (UIColor *)colorForKey:(NSString *)key;
/* hw.machine（iPhone15,3）→ 市场名（iPhone 14 Pro Max）；未收录机型给可读兜底 */
+ (NSString *)modelName:(nullable NSString *)productType;
/* rootless→无根、roothide→隐根、rootful→有根 */
+ (NSString *)jailbreakName:(nullable NSString *)type;
@end

/* 生成一个渐变圆角容器（供图标底色） */
UIImage *JMAppIconImage(UIImage *src, CGFloat size, CGFloat radius);

/* 读盘后立刻缩到 px 像素以内，避免把整张原图长期挂在模型里 */
UIImage *JMThumbnailImage(UIImage *src, CGFloat px);

NS_ASSUME_NONNULL_END