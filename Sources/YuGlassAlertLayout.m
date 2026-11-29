#import "YuGlassAlertLayout.h"

#import "YuGlassAlertConfig.h"
#import "YuGlassAlertLiquid.h"
#import "YuGlassAlertGlass.h"

#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

// iOS 26 button metrics (points).
static const CGFloat kYGLContentInset = 15.0;
static const CGFloat kYGLWideCardWidth = 328.0;

static const void *kYGLPillLayerKey = &kYGLPillLayerKey;
static const void *kYGLPillSavedFrameKey = &kYGLPillSavedFrameKey;
static const void *kYGLWideCardKey = &kYGLWideCardKey;

static const void *kYGLHiddenHairlinesKey = &kYGLHiddenHairlinesKey;
static const void *kYGLPillHostKey = &kYGLPillHostKey;
static const void *kYGLGroupHeightKey = &kYGLGroupHeightKey;
static const void *kYGLHUDKey = &kYGLHUDKey;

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

// UIKit sized the labels for the old, narrower card (and they sit in a padded
// container), so give them the full width by hand: width, height and position.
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
                if (objc_getAssociatedObject(card, &kYGLHUDKey) != sub) [labels addObject:(UILabel *)sub];
            } else {
                [queue addObject:sub];
            }
        }
    }

    for (UILabel *label in labels) {
        UIView *parent = label.superview;
        if (parent == nil || label.hidden) continue;

        for (UIView *ancestor = parent; ancestor != nil && ancestor != card; ancestor = ancestor.superview) {
            ancestor.clipsToBounds = NO;
        }

        const CGRect currentInCard = [label convertRect:label.bounds toView:card];
        CGSize fit = [label sizeThatFits:CGSizeMake(target, 10000.0)];
        if (fit.width > target) fit.width = target;
        if (fit.height < 8.0) fit.height = currentInCard.size.height;

        CGRect wanted = CGRectMake(kYGLContentInset, currentInCard.origin.y, target, fit.height);
        CGRect frame = [card convertRect:wanted toView:parent];
        if (!CGRectEqualToRect(CGRectIntegral(label.frame), CGRectIntegral(frame))) {
            label.frame = frame;
        }
        label.preferredMaxLayoutWidth = target;
    }
}

// Temporary readout so the device can tell us where the layout stops.
static void YGLHUD(UIView *card, NSString *text) {
    if (card == nil) return;
    UILabel *hud = objc_getAssociatedObject(card, &kYGLHUDKey);
    if (hud == nil) {
        hud = [[UILabel alloc] init];
        hud.font = [UIFont monospacedSystemFontOfSize:9.0 weight:UIFontWeightBold];
        hud.textColor = [UIColor colorWithRed:1.0 green:0.0 blue:1.0 alpha:1.0];
        hud.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.75];
        hud.numberOfLines = 0;
        hud.userInteractionEnabled = NO;
        hud.layer.zPosition = 900.0;
        objc_setAssociatedObject(card, &kYGLHUDKey, hud, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [card addSubview:hud];
    }
    hud.text = text;
    CGSize fit = [hud sizeThatFits:CGSizeMake(card.bounds.size.width - 8.0, 400.0)];
    hud.frame = CGRectMake(4.0, 4.0, MIN(fit.width, card.bounds.size.width - 8.0), fit.height);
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
}

static void YGLRestoreFrame(UIView *actionView) {
    NSValue *saved = objc_getAssociatedObject(actionView, &kYGLPillSavedFrameKey);
    if (saved != nil) {
        actionView.frame = [saved CGRectValue];
        objc_setAssociatedObject(actionView, &kYGLPillSavedFrameKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// Auto Layout owns the action group, so writing the action views' frames is
// futile: the group's layoutSubviews recomputes them on every pass. The fix is
// to move the action views out of the group and into a plain UIView we own —
// a plain container never re-lays out its children, so whatever frame we set
// sticks, while taps keep working because they are still the real action views.

// Deactivate every constraint on `owner` that references `target`.
static void YGLSeverConstraints(UIView *owner, UIView *target) {
    if (owner == nil || target == nil) return;
    NSMutableArray<NSLayoutConstraint *> *kill = [NSMutableArray array];
    for (NSLayoutConstraint *constraint in owner.constraints) {
        if (constraint.firstItem == target || constraint.secondItem == target) [kill addObject:constraint];
    }
    for (NSLayoutConstraint *constraint in kill) {
        @try { constraint.active = NO; } @catch (NSException *exception) { }
    }
}

static void YGLMakeFrameDriven(UIView *view) {
    view.translatesAutoresizingMaskIntoConstraints = YES;
    view.autoresizingMask = UIViewAutoresizingNone;
    for (NSLayoutConstraint *constraint in view.constraints) {
        if ((constraint.firstItem == view && (constraint.firstAttribute == NSLayoutAttributeWidth ||
                                              constraint.firstAttribute == NSLayoutAttributeHeight)) ||
            (constraint.secondItem == view && (constraint.secondAttribute == NSLayoutAttributeWidth ||
                                               constraint.secondAttribute == NSLayoutAttributeHeight))) {
            constraint.priority = 1.0;
        }
    }
}

// Move the action views into a host we control, once. The group keeps its
// height (a locked height constraint) so the card does not collapse.
static UIView *YGLEnsurePillHost(UIView *card, UIView *group, NSArray<UIView *> *actions,
                                 CGRect groupRectInCard) {
    UIView *host = objc_getAssociatedObject(card, &kYGLPillHostKey);
    if (host == nil) {
        host = [[UIView alloc] initWithFrame:card.bounds];
        host.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        host.autoresizesSubviews = NO;
        host.translatesAutoresizingMaskIntoConstraints = YES;
        host.clipsToBounds = NO;
        host.userInteractionEnabled = YES;
        host.layer.zPosition = 600.0;
        objc_setAssociatedObject(card, &kYGLPillHostKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [card addSubview:host];
        [card bringSubviewToFront:host];

        const CGFloat groupHeight = CGRectGetHeight(groupRectInCard);
        if (groupHeight > 1.0 && objc_getAssociatedObject(group, &kYGLGroupHeightKey) == nil) {
            objc_setAssociatedObject(group, &kYGLGroupHeightKey, @(groupHeight), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSLayoutConstraint *heightConstraint =
                [group.heightAnchor constraintEqualToConstant:groupHeight];
            heightConstraint.priority = 999.0;
            heightConstraint.active = YES;
        }
    }

    host.frame = card.bounds;

    for (UIView *actionView in actions) {
        if (actionView.superview == host) continue;
        UIView *oldParent = actionView.superview;
        YGLSeverConstraints(actionView, actionView);
        if (oldParent != nil) YGLSeverConstraints(oldParent, actionView);
        YGLSeverConstraints(group, actionView);
        [actionView removeFromSuperview];
        [host addSubview:actionView];
        YGLMakeFrameDriven(actionView);
    }
    return host;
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
    }
    UIView *host = objc_getAssociatedObject(card, &kYGLPillHostKey);
    if (host != nil) {
        [host removeFromSuperview];
        objc_setAssociatedObject(card, &kYGLPillHostKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    YGLRestoreHairlines(card);
}

static const void *kYGLPendingLayoutKey = &kYGLPendingLayoutKey;

static void YGLApplyLayoutNow(UIView *card);

// Apply at once, then once more after the presentation animation has settled:
// the alert re-lays out while it animates in, and the last pass has to win.
void YuGlassAlertApplyLayout(UIView *card) {
    YGLApplyLayoutNow(card);

    const NSInteger generation = [objc_getAssociatedObject(card, &kYGLPendingLayoutKey) integerValue] + 1;
    objc_setAssociatedObject(card, &kYGLPendingLayoutKey, @(generation), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakCard = card;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIView *settled = weakCard;
        if (settled == nil) return;
        if ([objc_getAssociatedObject(settled, &kYGLPendingLayoutKey) integerValue] != generation) return;
        YGLApplyLayoutNow(settled);
    });
}

static void YGLApplyLayoutNow(UIView *card) {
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
        YGLHUD(card, [NSString stringWithFormat:@"acts=%lu (not 2) card=%.0fx%.0f",
                      (unsigned long)actions.count, size.width, size.height]);
        return;
    }

    UIView *top = actions[0];
    UIView *bottom = actions[1];
    if (top.superview == nil || bottom.superview == nil) {
        for (UIView *actionView in actions) YGLStylePill(actionView, card, dark, scale);
        return;
    }

    // The two rows live in different wrappers on iOS 16, so use their closest
    // common ancestor as the frame of reference.
    NSMutableSet<UIView *> *ancestors = [NSMutableSet set];
    for (UIView *view = top; view != nil; view = view.superview) [ancestors addObject:view];
    UIView *container = bottom.superview;
    while (container != nil && ![ancestors containsObject:container]) container = container.superview;
    if (container == nil) container = card;

    // Re-parent into a plain container we own, so Auto Layout cannot keep
    // pulling the rows back to their original flush position.
    const CGRect topRect = [top convertRect:top.bounds toView:card];
    const CGRect bottomRect = [bottom convertRect:bottom.bounds toView:card];
    const CGRect groupRect = CGRectUnion(topRect, bottomRect);
    UIView *host = YGLEnsurePillHost(card, container, @[top, bottom], groupRect);

    // iOS 26 proportions: 31.5% of the card height tall, 8% off the bottom,
    // 5% in from the sides, 3.2% between them. The host spans the card, so
    // these are plain card coordinates.
    const CGFloat sideInset = MAX(size.width * 0.05, 14.0);
    const CGFloat pillGap = MAX(size.width * 0.032, 10.0);
    const CGFloat pillHeight = MIN(MAX(size.height * 0.315, 44.0), 58.0);
    const CGFloat bottomInset = MAX(size.height * 0.08, 10.0);
    const CGFloat pillWidth = (size.width - 2.0 * sideInset - pillGap) * 0.5;
    if (pillWidth < 40.0) return;

    const CGFloat pillY = size.height - bottomInset - pillHeight;
    const CGRect left = CGRectMake(sideInset, pillY, pillWidth, pillHeight);
    const CGRect right = CGRectMake(sideInset + pillWidth + pillGap, pillY, pillWidth, pillHeight);

    // Hide anything else the group used to show (separators / decorations).
    if (container != nil) {
        for (UIView *sibling in container.subviews) {
            if (![sibling ygl_isActionView] && YGLLayoutHasContent(sibling) == NO) sibling.hidden = YES;
        }
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    host.frame = card.bounds;
    top.transform = CGAffineTransformIdentity;
    bottom.transform = CGAffineTransformIdentity;
    if (!CGRectEqualToRect(top.frame, left)) top.frame = left;
    if (!CGRectEqualToRect(bottom.frame, right)) bottom.frame = right;
    [CATransaction commit];

    YGLStylePill(top, card, dark, scale);
    YGLStylePill(bottom, card, dark, scale);

    NSUInteger labelCount = 0;
    NSMutableArray<UIView *> *labelQueue = [NSMutableArray arrayWithObject:card];
    NSUInteger labelGuard = 0;
    while (labelQueue.count > 0 && labelGuard++ < 800) {
        UIView *view = labelQueue.firstObject;
        [labelQueue removeObjectAtIndex:0];
        for (UIView *sub in view.subviews) {
            if ([sub isKindOfClass:[UILabel class]]) {
                if (objc_getAssociatedObject(card, &kYGLHUDKey) != sub) labelCount++;
            } else {
                [labelQueue addObject:sub];
            }
        }
    }
    YGLHUD(card, [NSString stringWithFormat:@"acts=%lu host=%d labels=%lu\ncard=%.0fx%.0f pill=%.0f,%.0f %.0fx%.0f\ngroup=%.0f,%.0f %.0fx%.0f",
                  (unsigned long)actions.count,
                  (int)(top.superview == host && bottom.superview == host),
                  (unsigned long)labelCount,
                  size.width, size.height,
                  pillWidth, pillY, pillWidth, pillHeight,
                  groupRect.origin.x, groupRect.origin.y, groupRect.size.width, groupRect.size.height]);
}