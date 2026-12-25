#pragma once
#import "ENRMUIKit.h"

NS_ASSUME_NONNULL_BEGIN

/// A view that shows read-aloud text: a text view, or a code block or table that draws its own.
@interface ENRMReadAloudLeaf : NSObject
/// "text", "code" or "table".
@property (nonatomic, readonly, copy) NSString *kind;
/// What the view shows. Offsets into it are UTF-16, as in JavaScript.
@property (nonatomic, readonly, copy) NSString *text;
@end

/**
 * Paints the block being read and the word being spoken, without touching text storage or
 * layout. Text views get an ENRMReadAloudTint under their glyphs; code blocks and tables,
 * which draw their own text, get a translucent overlay. Leaves are numbered in document
 * order, including the text views inside block quotes.
 */
@interface ENRMReadAloudHighlighter : NSObject

- (instancetype)initWithHost:(RCTUIView *)host;

@property (nonatomic, strong, nullable) RCTUIColor *blockColor;
@property (nonatomic, strong, nullable) RCTUIColor *wordColor;

/// A plain tap on a text leaf while a highlight shows: the leaf and the UTF-16 offset.
@property (nonatomic, copy, nullable) void (^onTextPress)(NSInteger leaf, NSInteger offset);
/// The highlighted word's line, or the block's first line when no word shows, in host
/// coordinates. Called when that line moves.
@property (nonatomic, copy, nullable) void (^onRectChange)(CGRect rect, BOOL word);

/// Finds the leaves again and clears the highlight; their ranges may no longer hold.
- (NSArray<ENRMReadAloudLeaf *> *)reloadWithSegmentViews:(NSArray<RCTUIView *> *)segmentViews;

/// A leaf of -1 hides that part. A range is clamped to its leaf's text.
- (void)highlightBlockLeaf:(NSInteger)blockLeaf
                blockRange:(NSRange)blockRange
                  wordLeaf:(NSInteger)wordLeaf
                 wordRange:(NSRange)wordRange;

- (void)clear;

@end

NS_ASSUME_NONNULL_END
