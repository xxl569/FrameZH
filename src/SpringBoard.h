#import <UIKit/UIKit.h>

#define DEF_UIVIEW(class) @interface class : UIView \
@end

#define DEF_UIWINDOW(class) @interface class : UIWindow \
@end

#define DEF_UIVC(class) @interface class : UIViewController \
@end

@interface SBFWallpaperView : UIView
@property (nonatomic, readonly) UIView *contentView;
@end

DEF_UIWINDOW(SBCoverSheetWindow)

DEF_UIVC(CSCoverSheetViewController)
DEF_UIVC(SBHomeScreenViewController)
DEF_UIVC(SBAssistantRootViewController)
DEF_UIVC(CCUIModularControlCenterOverlayViewController)

@interface SBWallpaperController : NSObject
+ (id)sharedInstance;
@property (retain, nonatomic) SBFWallpaperView *sharedWallpaperView;
@property (retain, nonatomic) SBFWallpaperView *homescreenWallpaperView;
@property (retain, nonatomic) SBFWallpaperView *lockscreenWallpaperView;
@end

@interface SBLayoutState : NSObject
@property (nonatomic, readonly) NSSet *elements;
@end

@interface SBLayoutStateTransitionContext : NSObject
@property (nonatomic, readonly) SBLayoutState *fromLayoutState;
@property (nonatomic, readonly) SBLayoutState *toLayoutState;
@end
