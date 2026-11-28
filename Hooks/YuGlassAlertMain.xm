#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertPrivate.h"

// Liquid-glass look for the system UIAlertController card.
// This build only touches appearance (corner curve, rim, top sheen).
// It never changes frames, origins or constraints, so the alert can never
// shift or collapse.

static const CGFloat yu_glassalert_cardRadius  = 34.0;
static const CGFloat yu_glassalert_borderWidth = 0.85;
static const CGFloat yu_glassalert_highlight   = 0.28;

static const void *yu_glassalert_sheenKey = &yu_glassalert_sheenKey;
static const void *yu_glassalert_rimKey   = &yu_glassalert_rimKey;

static BOOL yu_glassalert_isOn(void) {
    return [[YuGlassAlertConfig yu_glassalert_shared] yu_glassalert_isEnabled];
}

// Only the narrow alert card; full-width action sheets are left alone.
static BOOL yu_glassalert_isAlertCard(UIView *v) {
    CGFloat w = v.bounds.size.width;
    return (w > 180.0 && w < 345.0);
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