#import "YuGlassAlertLayout.h"

#import "YuGlassAlertConfig.h"

#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

// iOS 26 button metrics (points).
static const CGFloat kYGLPillInsetX = 12.0;
static const CGFloat kYGLPillGap = 10.0;
static const CGFloat kYGLPillExtraHeight = 8.0;

static const void *kYGLPillLayerKey = &kYGLPillLayerKey;
static const void *kYGLPillSavedFrameKey = &kYGLPillSavedFrameKey;
static const void *kYGLPillStyledKey = &kYGLPillStyledKey;
static const void *kYGLHiddenHairlinesKey = &kYGLHiddenHairlinesKey;

@implementation UIView (YuGlassAlertLayoutAccess)

- (BOOL)ygl_isActionView {
    return [NSStringFromClass([self class]) containsString:@"ActionView"];
}

@end

static BOOL YGLiOS26ButtonsEnabled(void) {
    id value = [[YuGlassAlertConfig yu_glassalert_shared] yu_glassalert_valueForKey:@"iOS26Buttons"
                                                                     defaultValue:@(YES)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : YES;
}

// The leaf action views, top to bottom.
static NSArray<UIView *> *YGLCollectActionViews(UIView *card) {
    NSMutableArray<UIView *> *found = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:card];
    NSUInteger guard = 0;
    while (queue.count > 0 && guard++ < 800) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        for (UIView *sub in view.subviews) {
            if ([sub ygl_isActionView]) {
                [found addObject:sub];
            } else {
                [queue addObject:sub];
            }
        }
    }
    [found sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGRect ra = [a convertRect:a.bounds toView:card];
        CGRect rb = [b convertRect:b.bounds toView:card];
        if (fabs(CGRectGetMinY(ra) - CGRectGetMinY(rb)) < 1.0) {
            return CGRectGetMinX(ra) < CGRectGetMinX(rb) ? NSOrderedAscending : NSOrderedDescending;
        }
        return CGRectGetMinY(ra) < CGRectGetMinY(rb) ? NSOrderedAscending : NSOrderedDescending;
    }];
    return found;
}

// Separator hairlines between the rows, and the row backgrounds UIKit draws.
static void YGLHideHairlines(UIView *card) {
    if (objc_getAssociatedObject(card, &kYGLHiddenHairlinesKey) != nil) return;

    NSMutableArray<UIView *> *hidden = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:card];
    NSUInteger guard = 0;
    const CGFloat cardWidth = CGRectGetWidth(card.bounds);
    while (queue.count > 0 && guard++ < 800) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        for (UIView *sub in view.subviews) {
            const CGFloat h = CGRectGetHeight(sub.bounds);
            const CGFloat w = CGRectGetWidth(sub.bounds);
            if (h > 0.0 && h <= 1.2 && w >= cardWidth * 0.5 && sub.hidden == NO) {
                sub.hidden = YES;
                [hidden addObject:sub];
                continue;
            }
            [queue addObject:sub];
        }
    }
    objc_setAssociatedObject(card, &kYGLHiddenHairlinesKey, hidden, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void YGLRestoreHairlines(UIView *card) {
    NSArray<UIView *> *hidden = objc_getAssociatedObject(card, &kYGLHiddenHairlinesKey);
    for (UIView *view in hidden) view.hidden = NO;
    objc_setAssociatedObject(card, &kYGLHiddenHairlinesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// A translucent capsule behind the row's label, sized to the row's bounds.
static void YGLStylePill(UIView *actionView, BOOL dark, CGFloat scale) {
    CALayer *pill = objc_getAssociatedObject(actionView, &kYGLPillLayerKey);
    if (pill == nil) {
        pill = [CALayer layer];
        pill.zPosition = -10.0;
        objc_setAssociatedObject(actionView, &kYGLPillLayerKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [actionView.layer insertSublayer:pill atIndex:0];
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    pill.frame = actionView.layer.bounds;
    pill.cornerRadius = CGRectGetHeight(actionView.bounds) * 0.5;
    if (@available(iOS 13.0, *)) {
        pill.cornerCurve = kCACornerCurveContinuous;
    }
    pill.borderWidth = 0.5;
    if (dark) {
        pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;
        pill.borderColor = [UIColor colorWithWhite:1.0 alpha:0.24].CGColor;
    } else {
        pill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.62].CGColor;
        pill.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    }

    // The system draws its own row background / highlight; keep it subtle.
    if (objc_getAssociatedObject(actionView, &kYGLPillStyledKey) == nil) {
        objc_setAssociatedObject(actionView, &kYGLPillStyledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [CATransaction commit];
    (void)scale;
}

static void YGLRestoreFrame(UIView *actionView) {
    NSValue *saved = objc_getAssociatedObject(actionView, &kYGLPillSavedFrameKey);
    if (saved != nil) {
        actionView.frame = [saved CGRectValue];
        objc_setAssociatedObject(actionView, &kYGLPillSavedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

void YuGlassAlertTeardownLayout(UIView *card) {
    if (card == nil) return;
    for (UIView *actionView in YGLCollectActionViews(card)) {
        YGLRestoreFrame(actionView);
        CALayer *pill = objc_getAssociatedObject(actionView, &kYGLPillLayerKey);
        [pill removeFromSuperlayer];
        objc_setAssociatedObject(actionView, &kYGLPillLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(actionView, &kYGLPillStyledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    YGLRestoreHairlines(card);
}

void YuGlassAlertApplyLayout(UIView *card) {
    if (card == nil || card.window == nil) return;

    if (!YGLiOS26ButtonsEnabled()) {
        YuGlassAlertTeardownLayout(card);
        return;
    }

    const CGSize size = card.bounds.size;
    if (size.width < 60.0 || size.height < 60.0) return;

    // Action sheets are full width; leave them alone.
    CGFloat screenWidth = CGRectGetWidth(card.window.bounds);
    if (screenWidth > 0 && size.width > screenWidth * 0.9) return;

    NSArray<UIView *> *actions = YGLCollectActionViews(card);
    if (actions.count == 0) return;

    BOOL dark = (card.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    CGFloat scale = card.window.screen.scale > 0 ? card.window.screen.scale : 3.0;

    YGLHideHairlines(card);

    if (actions.count != 2) {
        // One row, or three and more: keep UIKit's stacking, just capsule each row.
        for (UIView *actionView in actions) {
            YGLStylePill(actionView, dark, scale);
        }
        return;
    }

    UIView *top = actions[0];
    UIView *bottom = actions[1];
    UIView *container = bottom.superview;
    if (container == nil || top.superview != container) {
        for (UIView *actionView in actions) YGLStylePill(actionView, dark, scale);
        return;
    }
    if (objc_getAssociatedObject(bottom, &kYGLPillSavedFrameKey) == nil) {
        objc_setAssociatedObject(bottom, &kYGLPillSavedFrameKey, [NSValue valueWithCGRect:bottom.frame],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(top, &kYGLPillSavedFrameKey, [NSValue valueWithCGRect:top.frame],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    const CGRect bottomInCard = [bottom convertRect:bottom.bounds toView:card];
    CGFloat pillHeight = CGRectGetHeight(bottomInCard) + kYGLPillExtraHeight;
    pillHeight = MIN(pillHeight, size.height * 0.34);
    if (pillHeight < 28.0) pillHeight = 28.0;

    const CGFloat pillWidth = (size.width - 2.0 * kYGLPillInsetX - kYGLPillGap) * 0.5;
    if (pillWidth < 40.0) return;
    const CGFloat pillY = size.height - kYGLPillInsetX - pillHeight;

    CGRect leftInCard = CGRectMake(kYGLPillInsetX, pillY, pillWidth, pillHeight);
    CGRect rightInCard = CGRectMake(kYGLPillInsetX + pillWidth + kYGLPillGap, pillY, pillWidth, pillHeight);

    CGRect left = [card convertRect:leftInCard toView:container];
    CGRect right = [card convertRect:rightInCard toView:container];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    top.frame = left;
    bottom.frame = right;
    [CATransaction commit];

    YGLStylePill(top, dark, scale);
    YGLStylePill(bottom, dark, scale);
}