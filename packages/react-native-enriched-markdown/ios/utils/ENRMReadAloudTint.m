#import "ENRMReadAloudTint.h"
#import "RuntimeKeys.h"
#import <objc/runtime.h>

static BOOL ENRMRangeIsSet(NSRange range)
{
  return range.location != NSNotFound && range.length > 0;
}

@implementation ENRMReadAloudTint

- (instancetype)init
{
  self = [super init];
  if (self) {
    _blockRange = NSMakeRange(NSNotFound, 0);
    _wordRange = NSMakeRange(NSNotFound, 0);
  }
  return self;
}

/// Calls `block` with each line's box of `range`, tight to its glyphs as on the web.
+ (void)enumerateLineRectsForCharacterRange:(NSRange)range
                              layoutManager:(NSLayoutManager *)layoutManager
                                     within:(NSRange)glyphsToShow
                                 usingBlock:(void (^)(CGRect rect, BOOL *stop))block
{
  NSTextStorage *storage = layoutManager.textStorage;
  if (!ENRMRangeIsSet(range) || NSMaxRange(range) > storage.length)
    return;
  NSRange glyphs = [layoutManager glyphRangeForCharacterRange:range actualCharacterRange:NULL];
  NSRange visible = NSIntersectionRange(glyphs, glyphsToShow);
  if (visible.length == 0)
    return;
  [layoutManager enumerateLineFragmentsForGlyphRange:visible
                                          usingBlock:^(CGRect rect, CGRect usedRect, NSTextContainer *container,
                                                       NSRange lineGlyphs, BOOL *stop) {
                                            NSRange part = NSIntersectionRange(lineGlyphs, visible);
                                            if (part.length == 0)
                                              return;
                                            CGRect box = [layoutManager boundingRectForGlyphRange:part
                                                                                  inTextContainer:container];
                                            // Keep paragraph spacing below the last line out of the box.
                                            CGFloat bottom = MIN(CGRectGetMaxY(box), CGRectGetMaxY(usedRect));
                                            box.size.height = MAX(0, bottom - box.origin.y);
                                            block(box, stop);
                                          }];
}

+ (CGRect)firstLineRectForCharacterRange:(NSRange)range layoutManager:(NSLayoutManager *)layoutManager
{
  __block CGRect first = CGRectNull;
  [self enumerateLineRectsForCharacterRange:range
                              layoutManager:layoutManager
                                     within:NSMakeRange(0, layoutManager.numberOfGlyphs)
                                 usingBlock:^(CGRect rect, BOOL *stop) {
                                   first = rect;
                                   *stop = YES;
                                 }];
  return first;
}

- (void)fillRange:(NSRange)range
            color:(RCTUIColor *)color
    layoutManager:(NSLayoutManager *)layoutManager
     glyphsToShow:(NSRange)glyphsToShow
          atPoint:(CGPoint)origin
{
  if (color == nil)
    return;
  [color setFill];
  [ENRMReadAloudTint enumerateLineRectsForCharacterRange:range
                                           layoutManager:layoutManager
                                                  within:glyphsToShow
                                              usingBlock:^(CGRect rect, BOOL *stop) {
                                                [UIBezierPathWithRoundedRect(CGRectOffset(rect, origin.x, origin.y), 0)
                                                    fill];
                                              }];
}

- (void)drawForGlyphRange:(NSRange)glyphsToShow layoutManager:(NSLayoutManager *)layoutManager atPoint:(CGPoint)origin
{
  // The colors are translucent so the selection, which iOS draws below the text, shows through.
  [self fillRange:_blockRange color:_blockColor layoutManager:layoutManager glyphsToShow:glyphsToShow atPoint:origin];
  [self fillRange:_wordRange color:_wordColor layoutManager:layoutManager glyphsToShow:glyphsToShow atPoint:origin];
}

@end

ENRMReadAloudTint *_Nullable ENRMReadAloudTintFor(NSLayoutManager *layoutManager, BOOL create)
{
  ENRMReadAloudTint *tint = objc_getAssociatedObject(layoutManager, kReadAloudTintKey);
  if (tint == nil && create) {
    tint = [[ENRMReadAloudTint alloc] init];
    objc_setAssociatedObject(layoutManager, kReadAloudTintKey, tint, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  return tint;
}
