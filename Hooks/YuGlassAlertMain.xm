#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertPrivate.h"

// Liquid-glass card for the system UIAlertController.
// Card defaults mirror GlassSuiteX: radius 34, width 328, border 0.85, highlight.

static const CGFloat yu_glassalert_cardRadius  = 34.0;
static const CGFloat yu_glassalert_cardWidth   = 328.0;
static const CGFloat yu_glassalert_borderWidth = 0.85;
static const CGFloat yu_glassalert_highlight   = 0.30;

static const void *yu_glassalert_sheenKey = &yu_glassalert_sheenKey;
static const void *yu_glassalert_rimKey   = &yu_glassalert_rimKey;
static const void *yu_glassalert_busyKey  = &yu_glassalert_busyKey;

static BOOL yu_glassalert_isOn(void) {
    return [[YuGlassAlertConfig yu_glassalert_shared] yu_glassalert_isEnabled];
}

// The card itself is narrow; action sheets span the full screen and stay untouched.
static BOOL yu_glassalert_isAlertCard(UIView *v) {
    CGFloat w = v.bounds.size.width;
    return (w > 180.0 && w < 345.0);
}

// Force the alert to 328pt wide and let the content re-flow, then fit the
// height to the new width so the card does not keep the old (tall) layout.
static void yu_glassalert_resize(UIView *v) {
    if (objc_getAssociatedObject(v, &yu_glassalert_busyKey) != nil) {
        return;
    }
    CGFloat w = v.bounds.size.width;
    if (fabs(w - yu_glassalert_cardWidth) <= 1.0) {
        return;
    }

    objc_setAssociatedObject(v, &yu_glassalert_busyKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    CGSize fit = [v systemLayoutSizeFittingSize:CGSizeMake(yu_glassalert_cardWidth, CGFLOAT_MAX)
                    withHorizontalFittingPriority:UILayoutPriorityRequired
                          verticalFittingPriority:UILayoutPriorityFittingSizeLevel];

    CGRect f = v.frame;
    f.size.width = yu_glassalert_cardWidth;
    if (fit.height > 20.0 && fit.height < 2000.0) {
        f.size.height = fit.height;
    }
    if (v.superview) {
        f.origin.x = (v.superview.bounds.size.width - yu_glassalert_cardWidth) * 0.5;
    }
    v.frame = f;

    objc_setAssociatedObject(v, &yu_glassalert_busyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void yu_glassalert_decorate(UIView *alertView) {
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

static void yu_glassalert_apply(UIView *v) {
    if (!v.window || !yu_glassalert_isOn() || !yu_glassalert_isAlertCard(v)) {
        return;
    }
    yu_glassalert_resize(v);
    yu_glassalert_decorate(v);
}

%group YuGlassAlertGroup

%hook _UIAlertControllerView

- (void)layoutSubviews {
    %orig;
    yu_glassalert_apply(self);
}

- (void)didMoveToWindow {
    %orig;
    yu_glassalert_apply(self);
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