#pragma once

#import <UIKit/UIKit.h>

// Replaces the official alert panel with a real liquid-glass backdrop:
// a snapshot of the scene behind the card, blurred + saturated for the body
// and refracted (CIGlassDistortion) in the rim band. Falls back gracefully.
FOUNDATION_EXPORT void YuGlassAlertApplyGlassBackdrop(UIView *alertView);
FOUNDATION_EXPORT void YuGlassAlertTeardownGlass(UIView *alertView);