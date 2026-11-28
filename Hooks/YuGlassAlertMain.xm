#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertPrivate.h"

// Liquid-glass look for the system UIAlertController card.
// Width is adjusted by editing the alert view's *existing* constraints
// (width, or leading/trailing) instead of touching its frame, so the card
// stays centred and its content re-flows.

static const CGFloat yu_glassalert_cardRadius  = 34.0;
static const CGFloat yu_glassalert_cardWidth   = 328.0;
static const CGFloat yu_glassalert_borderWidth = 0.85;
static const CGFloat yu_glassalert_highlight   = 0.28;

static const void *yu_glassalert_sheenKey   = &yu_glassalert_sheenKey;
static const void *yu_glassalert_rimKey     = &yu_glassalert_rimKey;
static const void *yu_glassalert_diagKey    = &yu_glassalert_diagKey;
static const void *yu_glassalert_widthKey   = &yu_glassalert_widthKey;

static BOOL yu_glassalert_isOn(void) {
    return [[YuGlassAlertConfig yu_glassalert_shared] yu_glassalert_isEnabled];
}

static BOOL yu_glassalert_isAlertCard(UIView *v) {
    CGFloat w = v.bounds.size.width;
    return (w > 180.0 && w < 345.0);
}

// Write the real constraint tree once, so the width logic can be verified.
static void yu_glassalert_dump(UIView *v) {
    if (objc_getAssociatedObject(v, &yu_glassalert_diagKey) != nil) {
        return;
    }
    objc_setAssociatedObject(v, &yu_glassalert_diagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"view=%@\nframe=%@\nbounds=%@\n", NSStringFromClass([v class]),
        NSStringFromCGRect(v.frame), NSStringFromCGRect(v.bounds)];
    [s appendFormat:@"superview=%@ frame=%@\ntranslates=%d\n",
        NSStringFromClass([v.superview class]),
        NSStringFromCGRect(v.superview ? v.superview.frame : CGRectZero),
        (int)v.translatesAutoresizingMaskIntoConstraints];

    [s appendString:@"\n-- self.constraints --\n"];
    for (NSLayoutConstraint *c in v.constraints) {
        [s appendFormat:@"item1=%@ attr1=%ld rel=%ld const=%.2f pri=%.0f\n",
            NSStringFromClass([(id)c.firstItem class]), (long)c.firstAttribute,
            (long)c.relation, (double)c.constant, (double)c.priority];
    }
    if (v.superview) {
        [s appendString:@"\n-- superview.constraints (touching view) --\n"];
        for (NSLayoutConstraint *c in v.superview.constraints) {
            if (c.firstItem != v && c.secondItem != v) continue;
            [s appendFormat:@"first=%@ a1=%ld rel=%ld const=%.2f pri=%.0f second=%@ a2=%ld\n",
                NSStringFromClass([(id)c.firstItem class]), (long)c.firstAttribute,
                (long)c.relation, (double)c.constant, (double)c.priority,
                NSStringFromClass([(id)c.secondItem class]), (long)c.secondAttribute];
        }
    }
    [s appendFormat:@"\n-- recursiveDescription --\n%@\n",
        [v performSelector:NSSelectorFromString(@"recursiveDescription")]];

    [s writeToFile:@"/var/mobile/Library/Preferences/com.yu.glassalert.diag.txt"
        atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// Try to widen by editing constraints that already exist. Never touches frame.
// If neither a width nor leading/trailing constraint is found, nothing happens.
static void yu_glassalert_widen(UIView *v) {
    UIView *sup = v.superview;
    if (sup == nil) return;
    CGFloat supW = sup.bounds.size.width;
    if (supW < 200.0) return;

    CGFloat margin = (supW > yu_glassalert_cardWidth)
                   ? (supW - yu_glassalert_cardWidth) * 0.5 : 20.0;

    BOOL hasWidth = NO;
    for (NSLayoutConstraint *c in v.constraints) {
        if (c.firstItem == v && c.secondItem == nil &&
            c.firstAttribute == NSLayoutAttributeWidth &&
            c.relation == NSLayoutRelationEqual) {
            hasWidth = YES;
            if (fabs(c.constant - yu_glassalert_cardWidth) > 0.5) {
                c.constant = yu_glassalert_cardWidth;
                objc_setAssociatedObject(v, &yu_glassalert_widthKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    }

    if (!hasWidth) {
        for (NSLayoutConstraint *c in sup.constraints) {
            if (c.firstItem != v || c.relation != NSLayoutRelationEqual) continue;
            NSLayoutAttribute a = c.firstAttribute;
            if (a == NSLayoutAttributeLeading || a == NSLayoutAttributeLeft) {
                if (fabs(c.constant - margin) > 0.5) c.constant = margin;
            } else if (a == NSLayoutAttributeTrailing || a == NSLayoutAttributeRight) {
                if (fabs(c.constant + margin) > 0.5) c.constant = -margin;
            }
        }
    }
}

static void yu_glassalert_decorate(UIView *alertView) {
    if (!alertView.window || !yu_glassalert_isOn() || !yu_glassalert_isAlertCard(alertView)) {
        return;
    }

    yu_glassalert_widen(alertView);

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

    yu_glassalert_dump(alertView);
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