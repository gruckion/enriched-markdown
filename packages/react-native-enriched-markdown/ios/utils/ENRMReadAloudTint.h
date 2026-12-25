#pragma once
#import "ENRMUIKit.h"

NS_ASSUME_NONNULL_BEGIN

/**
 * The read-aloud tint of one text view: the block being read and the word being spoken.
 * TextViewLayoutManager draws it under the glyphs, after the code backgrounds, so the text
 * storage, layout and selection stay unchanged. Store it with `ENRMReadAloudTintFor`.
 */
@interface ENRMReadAloudTint : NSObject

@property (nonatomic, assign) NSRange blockRange;
@property (nonatomic, assign) NSRange wordRange;
@property (nonatomic, strong, nullable) RCTUIColor *blockColor;
@property (nonatomic, strong, nullable) RCTUIColor *wordColor;

- (void)drawForGlyphRange:(NSRange)glyphsToShow layoutManager:(NSLayoutManager *)layoutManager atPoint:(CGPoint)origin;

/// The first line box of `range`, in text container coordinates, or CGRectNull.
+ (CGRect)firstLineRectForCharacterRange:(NSRange)range layoutManager:(NSLayoutManager *)layoutManager;

@end

#ifdef __cplusplus
extern "C" {
#endif

/// The tint stored on `layoutManager`, created on first use when `create` is YES.
ENRMReadAloudTint *_Nullable ENRMReadAloudTintFor(NSLayoutManager *layoutManager, BOOL create);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
