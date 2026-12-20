#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/* 液态玻璃卡片：毛玻璃 + 高光斜切 + 极细描边，圆角continuous。
   关闭「降低透明度」时自动退回纯色，避免无障碍设置下变成一坨糊。 */
@interface JMGlassView : UIView
@property (nonatomic, strong, readonly) UIVisualEffectView *blurView;
@property (nonatomic, assign) CGFloat glassRadius;
- (instancetype)initWithRadius:(CGFloat)radius tint:(nullable UIColor *)tint;
@end

/* 主界面背板：深色底 + 三团径向色斑，随 accent 变色 */
@interface JMLiquidBackdrop : UIView
- (instancetype)initWithFrame:(CGRect)frame
                       accent:(UIColor *)accent
                    secondary:(UIColor *)secondary;
- (void)setAccent:(UIColor *)accent secondary:(UIColor *)secondary;
@end

NS_ASSUME_NONNULL_END
