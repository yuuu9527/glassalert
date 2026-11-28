#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertPrivate.h"

// Liquid-glass card for the system UIAlertController.
// Defaults mirror GlassSuiteX's popup defaults: radius 34, width 328,
// border 0.85, top highlight, continuous corner curve.

static const CGFloat yu_glassalert_cardRadius    = 34.0;
static const CGFloat yu_glassalert_cardWidth     = 328.0;
static const CGFloat yu_glassalert_borderWidth   = 0.85;
static const CGFloat yu_glassalert_highlight     = 0.30;

static const void *yu_glassalert_sheenKey = &yu_glassalert_sheenKey;
static const void *yu_glassalert_rimKey   = &yu_glassalert_rimKey;
static const void *yu_glassalert_widthKey = &yu_glassalert_widthKey;

static BOOL yu_glassalert_isOn(void) {
    return [[YuGlassAlertConfig yu_glassalert_shared] yu_glassalert_isEnabled];
}

// Only restyle the classic alert card; action sheets are full-width and must
// stay untouched, otherwise their layout would break.
static BOOL yu_glassalert_isAlertCard(UIView *v) {
    CGFloat w = v.bounds.size.width;
    return (w > 0.0 && w < 340.0);
}

static void yu_glassalert_decorate(UIView *alertView) {
    if (!alertView.window || !yu_glassalert_isOn() || !yu_glassalert_isAlertCard(alertView)) {
        return;
    }

    CALayer *host = alertView.layer;
    host.cornerRadius = yu_glassalert_cardRadius;
    if (@available(iOS 13.0, *)) {
        host.cornerCurve = kCACornerCurveContinuous;
    }

    if (objc_getAssociatedObject(alertView, &yu_glassalert_rimKey) == nil) {
        host.borderWidth = yu_glassalert_borderWidth;
        host.borderColor = [UIColor colorWithWhite:1.0 alpha:0.24].CGColor;
        objc_setAssociatedObject(alertView, &yu_glassalert_rimKey, @YES,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Pin the card width to 328pt (breakable, so a stricter parent wins).
    if (objc_getAssociatedObject(alertView, &yu_glassalert_widthKey) == nil) {
        NSLayoutConstraint *width = [alertView.widthAnchor constraintEqualToConstant:yu_glassalert_cardWidth];
        width.priority = 999.0;
        width.active = YES;
        objc_setAssociatedObject(alertView, &yu_glassalert_widthKey, width,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    CAGradientLayer *sheen = objc_getAssociatedObject(alertView, &yu_glassalert_sheenKey);
    if (sheen == nil) {
        sheen = [CAGradientLayer layer];
        sheen.colors = @[
            (id)[UIColor colorWithWhite:1.0 alpha:yu_glassalert_highlight].CGColor,
            (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor
        ];
        sheen.startPoint = CGPointMake(0.5, 0.0);
        sheen.endPoint   = CGPointMake(0.5, 0.45);
        sheen.zPosition  = 10.0;
        [host addSublayer:sheen];
        objc_setAssociatedObject(alertView, &yu_glassalert_sheenKey, sheen,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    if (@available(iOS 13.0, *)) {
        sheen.cornerCurve = kCACornerCurveContinuous;
    }
    sheen.frame        = host.bounds;
    sheen.cornerRadius = host.cornerRadius;
}

%group YuGlassAlertGroup

%hook _UIAlertControllerView

- (void)layoutSubviews {
    %orig;
    yu_glassalert_decorate(self);
}

- (void)didMoveToWindow {
    %orig;
    yu_glassalert_decorate(self);
}

%end

%end

%ctor {
    @autoreleasepool {
        [YuGlassAlertConfig yu_glassalert_shared];

        if (objc_getClass("_UIAlertControllerView") != nil) {
            %init(YuGlassAlertGroup);
        }
    }
}