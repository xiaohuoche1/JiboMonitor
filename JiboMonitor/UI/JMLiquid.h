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

/* 给任意控制器铺背板：插到最底层、随父视图自适应 */
UIView *JMInstallBackdrop(UIView *host, UIColor *accent, UIColor *secondary);

/* 往父视图里加一块玻璃，返回它自己（frame 由调用方摆） */
JMGlassView *JMAddGlass(UIView *parent, CGFloat radius, UIColor * _Nullable tint);

NS_ASSUME_NONNULL_END
