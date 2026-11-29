#import "YuGlassAlertLayout.h"

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertLiquid.h"
#import "YuGlassAlertGlass.h"

#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

// iOS 26 button metrics (points).
static const CGFloat kYGLPillInsetX = 12.0;
static const CGFloat kYGLPillBottomInset = 18.0;
static const CGFloat kYGLContentInset = 18.0;
static const CGFloat kYGLWideCardWidth = 328.0;
static const CGFloat kYGLPillGap = 16.0;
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

// Separator hairlines between the rows: any thin line across the card.
static void YGLHideHairlines(UIView *card) {
    NSMutableArray<UIView *> *hidden =
        [objc_getAssociatedObject(card, &kYGLHiddenHairlinesKey) mutableCopy] ?: [NSMutableArray array];
    const CGFloat cardWidth = CGRectGetWidth(card.bounds);
    if (cardWidth < 40.0) return;

    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:card];
    NSUInteger guard = 0;
    while (queue.count > 0 && guard++ < 800) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        for (UIView *sub in view.subviews) {
            const CGFloat h = CGRectGetHeight(sub.bounds);
            const CGFloat w = CGRectGetWidth(sub.bounds);
            NSString *name = NSStringFromClass([sub class]);
            const BOOL named = [name containsString:@"Separator"] || [name containsString:@"Hairline"];
            if (!sub.hidden && (named || (h > 0.0 && h <= 4.0 && w >= cardWidth * 0.1))) {
                sub.hidden = YES;
                [hidden addObject:sub];
                continue;
            }
            [queue addObject:sub];
        }
    }
    // Some separators are bare layers, not views.
    NSMutableArray<UIView *> *layerQueue = [NSMutableArray arrayWithObject:card];
    NSUInteger layerGuard = 0;
    while (layerQueue.count > 0 && layerGuard++ < 800) {
        UIView *view = layerQueue.firstObject;
        [layerQueue removeObjectAtIndex:0];
        for (CALayer *sublayer in view.layer.sublayers) {
            const CGFloat lh = CGRectGetHeight(sublayer.bounds);
            const CGFloat lw = CGRectGetWidth(sublayer.bounds);
            if (lh > 0.0 && lh <= 4.0 && lw >= cardWidth * 0.1) sublayer.hidden = YES;
        }
        for (UIView *sub in view.subviews) [layerQueue addObject:sub];
    }

    objc_setAssociatedObject(card, &kYGLHiddenHairlinesKey, hidden, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void YGLRestoreHairlines(UIView *card) {
    NSArray<UIView *> *hidden = objc_getAssociatedObject(card, &kYGLHiddenHairlinesKey);
    for (UIView *view in hidden) view.hidden = NO;
    objc_setAssociatedObject(card, &kYGLHiddenHairlinesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// UIKit sized the labels for the old, narrower card, so they keep a wide side
// margin after the widening; hand them the extra width.
static void YGLSpanContent(UIView *card) {
    const CGFloat cardWidth = CGRectGetWidth(card.bounds);
    if (cardWidth < 100.0) return;
    const CGFloat target = cardWidth - 2.0 * kYGLContentInset;
    if (target < 80.0) return;

    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:card];
    NSUInteger guard = 0;
    while (queue.count > 0 && guard++ < 800) {
        UIView *view = queue.firstObject;
        [queue removeObjectAtIndex:0];
        for (UIView *sub in view.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) {
                [labels addObject:(UILabel *)sub];
            } else {
                [queue addObject:sub];
            }
        }
    }

    for (UILabel *label in labels) {
        if (label.preferredMaxLayoutWidth != target) label.preferredMaxLayoutWidth = target;

        NSMutableArray<NSLayoutConstraint *> *pool = [NSMutableArray array];
        if (label.constraints.count > 0) [pool addObjectsFromArray:label.constraints];
        if (label.superview.constraints.count > 0) [pool addObjectsFromArray:label.superview.constraints];
        for (NSLayoutConstraint *constraint in pool) {
            const BOOL width =
                (constraint.firstItem == label && constraint.firstAttribute == NSLayoutAttributeWidth) ||
                (constraint.secondItem == label && constraint.secondAttribute == NSLayoutAttributeWidth);
            if (width && constraint.constant > 60.0 && constraint.constant < cardWidth + 40.0) {
                constraint.constant = target;
            }
        }
    }
}

static BOOL YGLLayoutHasContent(UIView *view) {
    if ([view isKindOfClass:[UILabel class]] || [view isKindOfClass:[UIButton class]]) return YES;
    for (UIView *sub in view.subviews) {
        if (YGLLayoutHasContent(sub)) return YES;
    }
    return NO;
}

static UILabel *YGLFindLabel(UIView *view) {
    if ([view isKindOfClass:[UILabel class]]) return (UILabel *)view;
    for (UIView *sub in view.subviews) {
        UILabel *found = YGLFindLabel(sub);
        if (found != nil) return found;
    }
    return nil;
}

// 2 = destructive, 1 = cancel, 0 = default, -1 = unknown.
static NSInteger YGLActionStyle(UIView *actionView) {
    @try {
        id action = [actionView valueForKey:@"_action"];
        if (action != nil && [action respondsToSelector:NSSelectorFromString(@"style")]) {
            return [[action valueForKey:@"style"] integerValue];
        }
    } @catch (NSException *exception) {
    }
    return -1;
}

// The rows carry a fixed height and a bottom constraint, so a plain frame
// change is undone on the next pass; move the constraints instead.
static void YGLPinActionView(UIView *actionView, UIView *card, CGFloat height, CGFloat bottomInset) {
    NSMutableArray<NSLayoutConstraint *> *pool = [NSMutableArray array];
    if (actionView.constraints.count > 0) [pool addObjectsFromArray:actionView.constraints];
    UIView *container = actionView.superview;
    if (container.constraints.count > 0) [pool addObjectsFromArray:container.constraints];
    if (card.constraints.count > 0) [pool addObjectsFromArray:card.constraints];

    for (NSLayoutConstraint *constraint in pool) {
        const BOOL involves = (constraint.firstItem == actionView || constraint.secondItem == actionView);
        if (!involves) continue;

        const BOOL heightRule =
            (constraint.firstItem == actionView && constraint.firstAttribute == NSLayoutAttributeHeight) ||
            (constraint.secondItem == actionView && constraint.secondAttribute == NSLayoutAttributeHeight);
        if (heightRule && constraint.constant > 20.0 && constraint.constant < 120.0) {
            constraint.constant = height;
        }

        const BOOL bottomRule =
            (constraint.firstItem == actionView && constraint.firstAttribute == NSLayoutAttributeBottom) ||
            (constraint.secondItem == actionView && constraint.secondAttribute == NSLayoutAttributeBottom);
        if (bottomRule) {
            if (constraint.firstItem == actionView) constraint.constant = -bottomInset;
            else constraint.constant = bottomInset;
        }
    }
}

// Cancel: light blue. Destructive: red. Both with white labels, no white rim.
static void YGLStylePill(UIView *actionView, UIView *card, BOOL dark, CGFloat scale) {
    const CGSize size = actionView.bounds.size;
    if (size.width < 8.0 || size.height < 8.0) return;
    (void)card;
    (void)scale;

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
    pill.borderWidth = 0.0;

    NSInteger style = YGLActionStyle(actionView);
    UILabel *label = YGLFindLabel(actionView);
    BOOL destructive = (style == 2);
    if (style < 0 && label != nil && label.textColor != nil) {
        CGFloat r = 0, g = 0, b = 0, a = 0;
        if ([label.textColor getRed:&r green:&g blue:&b alpha:&a] && r > 0.5 && g < 0.45 && b < 0.45) {
            destructive = YES;
        }
    }
    UIColor *fill = destructive
        ? [UIColor colorWithRed:0.93 green:0.30 blue:0.27 alpha:1.0]
        : [UIColor colorWithRed:0.36 green:0.61 blue:0.96 alpha:1.0];
    pill.backgroundColor = fill.CGColor;

    if (label != nil) {
        if (label.attributedText.length > 0) {
            NSMutableAttributedString *text = [label.attributedText mutableCopy];
            [text addAttribute:NSForegroundColorAttributeName value:[UIColor whiteColor]
                         range:NSMakeRange(0, text.length)];
            label.attributedText = text;
        }
        label.textColor = [UIColor whiteColor];
    }
    [CATransaction commit];

    CALayer *staleRim = objc_getAssociatedObject(actionView, &kYGLPillRimKey);
    [staleRim removeFromSuperlayer];
    objc_setAssociatedObject(actionView, &kYGLPillRimKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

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
    YGLSpanContent(card);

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

    // The actions container should only hold the two rows; anything else in it
    // is a separator or a decoration.
    for (UIView *sibling in container.subviews) {
        if (sibling == top || sibling == bottom) continue;
        if (![sibling ygl_isActionView] && YGLLayoutHasContent(sibling) == NO) sibling.hidden = YES;
    }

    const CGFloat fixedHeight = MAX(pillHeight, 44.0);
    YGLPinActionView(top, card, fixedHeight, kYGLPillBottomInset);
    YGLPinActionView(bottom, card, fixedHeight, kYGLPillBottomInset);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    top.frame = left;
    bottom.frame = right;
    [CATransaction commit];

    YGLStylePill(top, card, dark, scale);
    YGLStylePill(bottom, card, dark, scale);
}