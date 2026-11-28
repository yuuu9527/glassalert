#pragma once

#import <UIKit/UIKit.h>

// Port of winaviation/liquid-web (lg-component.js) to Core Animation.
// Applies a liquid-glass rim (angle-based specular highlight), a bezel
// thickness band and chromatic fringes to a system alert card.
FOUNDATION_EXPORT void YuGlassAlertDecorateView(UIView *view);