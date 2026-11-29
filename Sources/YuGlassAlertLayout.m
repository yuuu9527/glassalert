#import "YuGlassAlertLayout.h"

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertLiquid.h"
#import "YuGlassAlertGlass.h"

#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

// iOS 26 button metrics (points).
static const CGFloat kYGLPillInsetX = 12.0;
static const CGFloat kYGLPillBottomInset = 14.0;
static const CGFloat kYGLWideCardWidth = 328.0;
static const CGFloat kYGLPillGap = 10.0;
static const CGFloat kYGLPillExtraHeight = 8.0;

static const void *kYGLPillLayerKey = &kYGLPillLayerKey;
static const void *kYGLPillSavedFrameKey = &kYGLPillSavedFrameKey;
static const void *kYGLPillStyledKey = &kYGLPillStyledKey;
static const void *kYGLPillRimKey = &kYGLPillRimKey;
static const void *kYGLWideCardKey = &kYGLWideCardKey;
static const void *kYGLHeightSetKey = &kYGLHeightSetKey;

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

// A clear-glass capsule: the backdrop shows straight through (with a faint
// white lift) instead of a flat fill, so the buttons read like iOS 26 glass.
static UIImage *YGLPillGlassImage(UIImage *capture, CGRect rect, CGSize size, CGFloat scale, BOOL dark) {
    CGImageRef source = capture.CGImage;
    if (source == NULL) return nil;
    CGRect clipped = CGRectIntersection(rect, CGRectMake(0, 0, CGImageGetWidth(source), CGImageGetHeight(source)));
    if (CGRectIsEmpty(clipped)) return nil;
    CGImageRef crop = CGImageCreateWithImageInRect(source, CGRectIntegral(clipped));
    if (crop == NULL) return nil;

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = scale;
    format.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextDrawImage(ctx.CGContext, CGRectMake(0, 0, size.width, size.height), crop);
        [[UIColor colorWithWhite:1.0 alpha:dark ? 0.05 : 0.16] setFill];
        CGContextFillRect(ctx.CGContext, CGRectMake(0, 0, size.width, size.height));
    }];
    CGImageRelease(crop);
    return image;
}

static NSCache *YGLRimCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 12;
    });
    return cache;
}

static NSCache *YGLPillGlassCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [[NSCache alloc] init]; cache.countLimit = 12; });
    return cache;
}

static void YGLStylePill(UIView *actionView, UIView *card, BOOL dark, CGFloat scale) {
    const CGSize size = actionView.bounds.size;
    if (size.width < 8.0 || size.height < 8.0) return;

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
    pill.cornerRadius = size.height * 0.5;
    pill.masksToBounds = YES;
    if (@available(iOS 13.0, *)) {
        pill.cornerCurve = kCACornerCurveContinuous;
    }
    pill.borderWidth = 0.5;

    // Prefer the clear-glass snapshot; fall back to a flat fill.
    UIImage *capture = YuGlassAlertBackdropCapture(card);
    CGRect windowRect = [actionView convertRect:actionView.bounds toView:actionView.window];
    NSString *glassKey = [NSString stringWithFormat:@"%.0f,%.0f,%.0f,%.0f@%.1f_%d",
                          windowRect.origin.x, windowRect.origin.y, size.width, size.height, scale, dark ? 1 : 0];
    if (capture != nil && capture.CGImage != NULL) {
        id cached = [YGLPillGlassCache() objectForKey:glassKey];
        if (cached == nil) {
            UIImage *glass = YGLPillGlassImage(capture, windowRect, size, scale, dark);
            if (glass != nil) {
                cached = (__bridge id)glass.CGImage;
                [YGLPillGlassCache() setObject:cached forKey:glassKey];
            }
        }
        pill.contents = cached;
        pill.contentsScale = scale;
        pill.backgroundColor = [UIColor clearColor].CGColor;
    } else {
        pill.contents = nil;
        pill.backgroundColor = dark ? [UIColor colorWithWhite:1.0 alpha:0.10].CGColor
                                   : [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
    }
    pill.borderColor = dark ? [UIColor colorWithWhite:1.0 alpha:0.22].CGColor
                            : [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    [CATransaction commit];

    CALayer *rim = objc_getAssociatedObject(actionView, &kYGLPillRimKey);
    if (rim == nil) {
        rim = [CALayer layer];
        rim.zPosition = -5.0;
        rim.contentsGravity = kCAGravityResize;
        objc_setAssociatedObject(actionView, &kYGLPillRimKey, rim, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [actionView.layer addSublayer:rim];
    }
    NSString *key = [NSString stringWithFormat:@"%.1fx%.1f@%.1f_%d", size.width, size.height, scale, dark ? 1 : 0];
    if (![rim.name isEqualToString:key]) {
        id cached = [YGLRimCache() objectForKey:key];
        if (cached == nil) {
            CGImageRef image = YuGlassAlertCreateSpecularRim(CGSizeMake(size.width * scale, size.height * scale),
                                                            size.height * 0.5 * scale,
                                                            dark ? 0.95 : 0.55);
            if (image != NULL) {
                cached = (__bridge_transfer id)image;
                [YGLRimCache() setObject:cached forKey:key];
            }
        }
        rim.contents = cached;
        rim.name = key;
    }
    rim.frame = actionView.layer.bounds;
    rim.contentsScale = scale;

    if (objc_getAssociatedObject(actionView, &kYGLPillStyledKey) == nil) {
        objc_setAssociatedObject(actionView, &kYGLPillStyledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void YGLRestoreFrame(UIView *actionView) {
    NSValue *saved = objc_getAssociatedObject(actionView, &kYGLPillSavedFrameKey);
    if (saved != nil) {
        actionView.frame = [saved CGRectValue];
        objc_setAssociatedObject(actionView, &kYGLPillSavedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// Moving two stacked rows side by side frees a row of vertical space; drop the
// card's height so the buttons sit just under the message like iOS 26.
static void YGLShrinkCard(UIView *card, CGFloat shrinkBy) {
    if (shrinkBy < 1.0 || card == nil) return;
    if (objc_getAssociatedObject(card, &kYGLHeightSetKey) != nil) return;
    objc_setAssociatedObject(card, &kYGLHeightSetKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSMutableArray<NSLayoutConstraint *> *pool = [NSMutableArray array];
    if (card.constraints.count > 0) [pool addObjectsFromArray:card.constraints];
    if (card.superview.constraints.count > 0) [pool addObjectsFromArray:card.superview.constraints];

    BOOL changed = NO;
    for (NSLayoutConstraint *constraint in pool) {
        BOOL height = (constraint.firstItem == card && constraint.firstAttribute == NSLayoutAttributeHeight) ||
                      (constraint.secondItem == card && constraint.secondAttribute == NSLayoutAttributeHeight);
        if (!height) continue;
        const CGFloat next = constraint.constant - shrinkBy;
        if (constraint.constant > 60.0 && constraint.constant < 500.0 && next > 60.0) {
            constraint.constant = next;
            changed = YES;
        }
    }
    if (!changed) {
        NSLayoutConstraint *heightConstraint =
            [card.heightAnchor constraintEqualToConstant:MAX(60.0, CGRectGetHeight(card.bounds) - shrinkBy)];
        heightConstraint.priority = 999.0;
        heightConstraint.active = YES;
    }
}

// The iOS 26 alert is wider than the iOS 16 one; nudge whatever width
// constraint already exists, once.
static void YGLWidenCard(UIView *card) {
    if (objc_getAssociatedObject(card, &kYGLWideCardKey) != nil) return;
    objc_setAssociatedObject(card, &kYGLWideCardKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (CGRectGetWidth(card.bounds) >= kYGLWideCardWidth - 1.0) return;

    NSMutableArray<NSLayoutConstraint *> *pool = [NSMutableArray array];
    if (card.constraints.count > 0) [pool addObjectsFromArray:card.constraints];
    if (card.superview.constraints.count > 0) [pool addObjectsFromArray:card.superview.constraints];

    BOOL changed = NO;
    for (NSLayoutConstraint *constraint in pool) {
        BOOL width = (constraint.firstItem == card && constraint.firstAttribute == NSLayoutAttributeWidth) ||
                     (constraint.secondItem == card && constraint.secondAttribute == NSLayoutAttributeWidth);
        if (!width) continue;
        if (constraint.constant > 180.0 && constraint.constant < kYGLWideCardWidth + 40.0) {
            constraint.constant = kYGLWideCardWidth;
            changed = YES;
        }
    }
    if (!changed) {
        NSLayoutConstraint *widthConstraint =
            [card.widthAnchor constraintEqualToConstant:kYGLWideCardWidth];
        widthConstraint.priority = 999.0;
        widthConstraint.active = YES;
    }
}

void YuGlassAlertTeardownLayout(UIView *card) {
    if (card == nil) return;
    for (UIView *actionView in YGLCollectActionViews(card)) {
        YGLRestoreFrame(actionView);
        CALayer *pill = objc_getAssociatedObject(actionView, &kYGLPillLayerKey);
        [pill removeFromSuperlayer];
        objc_setAssociatedObject(actionView, &kYGLPillLayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CALayer *rim = objc_getAssociatedObject(actionView, &kYGLPillRimKey);
        [rim removeFromSuperlayer];
        objc_setAssociatedObject(actionView, &kYGLPillRimKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
    YGLWidenCard(card);

    if (actions.count != 2) {
        // One row, or three and more: keep UIKit's stacking, just capsule each row.
        for (UIView *actionView in actions) {
            YGLStylePill(actionView, card, dark, scale);
        }
        return;
    }

    UIView *top = actions[0];
    UIView *bottom = actions[1];
    UIView *container = bottom.superview;
    if (container == nil || top.superview != container) {
        for (UIView *actionView in actions) YGLStylePill(actionView, card, dark, scale);
        return;
    }
    if (objc_getAssociatedObject(bottom, &kYGLPillSavedFrameKey) == nil) {
        const CGRect originalTop = top.frame;
        const CGRect originalBottom = bottom.frame;
        objc_setAssociatedObject(bottom, &kYGLPillSavedFrameKey, [NSValue valueWithCGRect:originalBottom],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(top, &kYGLPillSavedFrameKey, [NSValue valueWithCGRect:originalTop],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        const CGFloat freed = CGRectGetMinY(originalBottom) - CGRectGetMinY(originalTop);
        YGLShrinkCard(card, freed);
    }

    const CGRect bottomInCard = [bottom convertRect:bottom.bounds toView:card];
    CGFloat pillHeight = CGRectGetHeight(bottomInCard) + kYGLPillExtraHeight;
    pillHeight = MIN(pillHeight, size.height * 0.34);
    if (pillHeight < 28.0) pillHeight = 28.0;

    const CGFloat pillWidth = (size.width - 2.0 * kYGLPillInsetX - kYGLPillGap) * 0.5;
    if (pillWidth < 40.0) return;
    const CGFloat pillY = size.height - kYGLPillBottomInset - pillHeight;

    CGRect leftInCard = CGRectMake(kYGLPillInsetX, pillY, pillWidth, pillHeight);
    CGRect rightInCard = CGRectMake(kYGLPillInsetX + pillWidth + kYGLPillGap, pillY, pillWidth, pillHeight);

    CGRect left = [card convertRect:leftInCard toView:container];
    CGRect right = [card convertRect:rightInCard toView:container];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    top.frame = left;
    bottom.frame = right;
    [CATransaction commit];

    YGLStylePill(top, card, dark, scale);
    YGLStylePill(bottom, card, dark, scale);
}