#import "ENRMReadAloudHighlighter.h"
#import "ENRMCodeBlockContainerView.h"
#import "ENRMContainerNodeView.h"
#import "ENRMReadAloudTint.h"
#import "ENRMTextHitTest.h"
#import "EnrichedMarkdownInternalText.h"
#import "LinkTapUtils.h"
#import "TableContainerView.h"

static const NSRange ENRMNoRange = {NSNotFound, 0};

@implementation ENRMReadAloudLeaf

- (instancetype)initWithKind:(NSString *)kind text:(NSString *)text
{
  self = [super init];
  if (self) {
    _kind = [kind copy];
    _text = [text copy];
  }
  return self;
}

@end

#if !TARGET_OS_OSX
@interface ENRMReadAloudHighlighter () <UIGestureRecognizerDelegate>
@end
#endif

@implementation ENRMReadAloudHighlighter {
  __weak RCTUIView *_host;
  NSArray<RCTUIView *> *_leaves;
  NSInteger _blockLeaf;
  NSRange _blockRange;
  NSInteger _wordLeaf;
  NSRange _wordRange;
  RCTUIView *_overlay;
  NSMapTable<RCTUIView *, ENRMTapRecognizer *> *_taps;
  CGRect _reportedRect;
  BOOL _reportedWord;
}

- (instancetype)initWithHost:(RCTUIView *)host
{
  self = [super init];
  if (self) {
    _host = host;
    _leaves = @[];
    _blockLeaf = -1;
    _blockRange = ENRMNoRange;
    _wordLeaf = -1;
    _wordRange = ENRMNoRange;
    _taps = [NSMapTable weakToStrongObjectsMapTable];
    _reportedRect = CGRectNull;
  }
  return self;
}

static void ENRMCollectLeaves(NSArray<RCTUIView *> *views, NSMutableArray<RCTUIView *> *leaves)
{
  for (RCTUIView *view in views) {
    if ([view isKindOfClass:[EnrichedMarkdownInternalText class]] ||
        [view isKindOfClass:[ENRMCodeBlockContainerView class]] || [view isKindOfClass:[TableContainerView class]]) {
      [leaves addObject:view];
    } else if ([view isKindOfClass:[ENRMContainerNodeView class]]) {
      ENRMCollectLeaves(((ENRMContainerNodeView *)view).segmentViews, leaves);
    }
  }
}

static ENRMReadAloudLeaf *ENRMLeafInfo(RCTUIView *view)
{
  if ([view isKindOfClass:[EnrichedMarkdownInternalText class]]) {
    NSString *text = ((EnrichedMarkdownInternalText *)view).textView.textStorage.string;
    return [[ENRMReadAloudLeaf alloc] initWithKind:@"text" text:text ?: @""];
  }
  if ([view isKindOfClass:[ENRMCodeBlockContainerView class]]) {
    return [[ENRMReadAloudLeaf alloc] initWithKind:@"code" text:((ENRMCodeBlockContainerView *)view).readAloudText];
  }
  return [[ENRMReadAloudLeaf alloc] initWithKind:@"table" text:((TableContainerView *)view).readAloudText];
}

- (NSArray<ENRMReadAloudLeaf *> *)reloadWithSegmentViews:(NSArray<RCTUIView *> *)segmentViews
{
  [self clear];
  NSMutableArray<RCTUIView *> *leaves = [NSMutableArray array];
  ENRMCollectLeaves(segmentViews, leaves);
  _leaves = [leaves copy];
  NSMutableArray<ENRMReadAloudLeaf *> *info = [NSMutableArray arrayWithCapacity:leaves.count];
  for (RCTUIView *leaf in leaves) {
    [info addObject:ENRMLeafInfo(leaf)];
  }
  return info;
}

- (nullable RCTUIView *)leafAt:(NSInteger)index
{
  return index >= 0 && index < (NSInteger)_leaves.count ? _leaves[index] : nil;
}

- (nullable NSLayoutManager *)layoutManagerOfLeaf:(NSInteger)index
{
  RCTUIView *leaf = [self leafAt:index];
  if (![leaf isKindOfClass:[EnrichedMarkdownInternalText class]])
    return nil;
#if !TARGET_OS_OSX
  return ((EnrichedMarkdownInternalText *)leaf).textView.layoutManager;
#else
  return nil;
#endif
}

static NSRange ENRMClampRange(NSRange range, NSUInteger length)
{
  if (range.location == NSNotFound || range.location >= length)
    return ENRMNoRange;
  return NSMakeRange(range.location, MIN(range.length, length - range.location));
}

- (void)setTintOnLeaf:(NSInteger)index block:(NSRange)block word:(NSRange)word
{
  NSLayoutManager *layoutManager = [self layoutManagerOfLeaf:index];
  if (layoutManager == nil)
    return;
  ENRMReadAloudTint *tint = ENRMReadAloudTintFor(layoutManager, YES);
  NSUInteger length = layoutManager.textStorage.length;
  NSRange nextBlock = ENRMClampRange(block, length);
  NSRange nextWord = ENRMClampRange(word, length);
  // Repaint only what changed: the old and new word, and the block when it moves.
  NSMutableArray<NSValue *> *dirty = [NSMutableArray array];
  if (!NSEqualRanges(tint.blockRange, nextBlock)) {
    [dirty addObject:[NSValue valueWithRange:tint.blockRange]];
    [dirty addObject:[NSValue valueWithRange:nextBlock]];
  }
  if (!NSEqualRanges(tint.wordRange, nextWord)) {
    [dirty addObject:[NSValue valueWithRange:tint.wordRange]];
    [dirty addObject:[NSValue valueWithRange:nextWord]];
  }
  tint.blockColor = _blockColor;
  tint.wordColor = _wordColor;
  tint.blockRange = nextBlock;
  tint.wordRange = nextWord;
  for (NSValue *value in dirty) {
    NSRange range = value.rangeValue;
    if (range.location != NSNotFound && range.length > 0 && NSMaxRange(range) <= length) {
      [layoutManager invalidateDisplayForCharacterRange:range];
    }
  }
}

- (void)showOverlayOnLeaf:(nullable RCTUIView *)leaf
{
#if !TARGET_OS_OSX
  if (leaf == nil || [leaf isKindOfClass:[EnrichedMarkdownInternalText class]]) {
    [_overlay removeFromSuperview];
    return;
  }
  if (_overlay == nil) {
    _overlay = [[UIView alloc] init];
    _overlay.userInteractionEnabled = NO;
    _overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  }
  _overlay.backgroundColor = _blockColor;
  _overlay.layer.cornerRadius = leaf.layer.cornerRadius;
  _overlay.frame = leaf.bounds;
  if (_overlay.superview != leaf) {
    [leaf addSubview:_overlay];
  } else {
    [leaf bringSubviewToFront:_overlay];
  }
#endif
}

- (void)highlightBlockLeaf:(NSInteger)blockLeaf
                blockRange:(NSRange)blockRange
                  wordLeaf:(NSInteger)wordLeaf
                 wordRange:(NSRange)wordRange
{
  NSInteger previousBlockLeaf = _blockLeaf;
  NSInteger previousWordLeaf = _wordLeaf;
  _blockLeaf = [self leafAt:blockLeaf] != nil ? blockLeaf : -1;
  _blockRange = _blockLeaf == -1 ? ENRMNoRange : blockRange;
  _wordLeaf = [self leafAt:wordLeaf] != nil ? wordLeaf : -1;
  _wordRange = _wordLeaf == -1 ? ENRMNoRange : wordRange;

  NSMutableIndexSet *touched = [NSMutableIndexSet indexSet];
  for (NSNumber *leaf in @[ @(previousBlockLeaf), @(previousWordLeaf), @(_blockLeaf), @(_wordLeaf) ]) {
    if (leaf.integerValue >= 0)
      [touched addIndex:leaf.unsignedIntegerValue];
  }
  [touched enumerateIndexesUsingBlock:^(NSUInteger leaf, BOOL *stop) {
    [self setTintOnLeaf:(NSInteger)leaf
                  block:(NSInteger)leaf == self->_blockLeaf ? self->_blockRange : ENRMNoRange
                   word:(NSInteger)leaf == self->_wordLeaf ? self->_wordRange : ENRMNoRange];
  }];
  // Code blocks and tables draw their own text, so the whole box is tinted instead.
  [self showOverlayOnLeaf:[self leafAt:_blockLeaf != -1 ? _blockLeaf : _wordLeaf]];
  [self updateTaps];
  [self reportRect];
}

- (void)clear
{
  [self highlightBlockLeaf:-1 blockRange:ENRMNoRange wordLeaf:-1 wordRange:ENRMNoRange];
}

- (void)setBlockColor:(RCTUIColor *)blockColor
{
  _blockColor = blockColor;
  [self repaintColors];
}

- (void)setWordColor:(RCTUIColor *)wordColor
{
  _wordColor = wordColor;
  [self repaintColors];
}

- (void)repaintColors
{
  for (NSInteger leaf = 0; leaf < (NSInteger)_leaves.count; leaf++) {
    NSLayoutManager *layoutManager = [self layoutManagerOfLeaf:leaf];
    ENRMReadAloudTint *tint = layoutManager == nil ? nil : ENRMReadAloudTintFor(layoutManager, NO);
    if (tint == nil)
      continue;
    tint.blockColor = _blockColor;
    tint.wordColor = _wordColor;
    [layoutManager invalidateDisplayForCharacterRange:NSMakeRange(0, layoutManager.textStorage.length)];
  }
#if !TARGET_OS_OSX
  _overlay.backgroundColor = _blockColor;
#endif
}

#pragma mark - Follow

- (CGRect)hostRectForLeaf:(NSInteger)index range:(NSRange)range
{
  RCTUIView *leaf = [self leafAt:index];
  RCTUIView *host = _host;
  if (leaf == nil || host == nil)
    return CGRectNull;
#if !TARGET_OS_OSX
  if ([leaf isKindOfClass:[EnrichedMarkdownInternalText class]]) {
    UITextView *textView = ((EnrichedMarkdownInternalText *)leaf).textView;
    CGRect line = [ENRMReadAloudTint firstLineRectForCharacterRange:ENRMClampRange(range, textView.textStorage.length)
                                                      layoutManager:textView.layoutManager];
    if (CGRectIsNull(line))
      return CGRectNull;
    UIEdgeInsets inset = textView.textContainerInset;
    return [textView convertRect:CGRectOffset(line, inset.left, inset.top) toView:host];
  }
  return [leaf convertRect:leaf.bounds toView:host];
#else
  return CGRectNull;
#endif
}

- (void)reportRect
{
  BOOL word = _wordLeaf != -1;
  CGRect rect = word ? [self hostRectForLeaf:_wordLeaf range:_wordRange]
                     : [self hostRectForLeaf:_blockLeaf range:_blockRange];
  if (CGRectIsNull(rect))
    return;
  // One event per line, not per word.
  if (!CGRectIsNull(_reportedRect) && word == _reportedWord && fabs(rect.origin.y - _reportedRect.origin.y) < 0.5)
    return;
  _reportedRect = rect;
  _reportedWord = word;
  if (self.onRectChange)
    self.onRectChange(rect, word);
}

#pragma mark - Tap to jump

- (void)updateTaps
{
#if !TARGET_OS_OSX
  BOOL active = _blockLeaf != -1 || _wordLeaf != -1;
  if (!active) {
    _reportedRect = CGRectNull;
  }
  for (RCTUIView *leaf in _leaves) {
    if (![leaf isKindOfClass:[EnrichedMarkdownInternalText class]])
      continue;
    UITextView *textView = ((EnrichedMarkdownInternalText *)leaf).textView;
    ENRMTapRecognizer *tap = [_taps objectForKey:textView];
    if (active && tap == nil) {
      tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(textTapped:)];
      tap.cancelsTouchesInView = NO;
      tap.delegate = self;
      [textView addGestureRecognizer:tap];
      [_taps setObject:tap forKey:textView];
    } else if (!active && tap != nil) {
      [textView removeGestureRecognizer:tap];
      [_taps removeObjectForKey:textView];
    }
  }
#endif
}

#if !TARGET_OS_OSX
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other
{
  return YES;
}

- (void)textTapped:(UITapGestureRecognizer *)recognizer
{
  UITextView *textView = (UITextView *)recognizer.view;
  // A tap that ends a selection, or one on a link, image or pill, is not a jump.
  if (textView.selectedRange.length > 0 || linkURLAtTapLocation(textView, recognizer) != nil)
    return;
  NSUInteger index = ENRMCharacterIndexForTap(textView, recognizer);
  if (index == NSNotFound || index >= textView.textStorage.length)
    return;
  if ([textView.textStorage attribute:NSAttachmentAttributeName atIndex:index effectiveRange:NULL] != nil)
    return;
  NSUInteger leaf = [_leaves indexOfObjectPassingTest:^BOOL(RCTUIView *view, NSUInteger i, BOOL *stop) {
    return [view isKindOfClass:[EnrichedMarkdownInternalText class]] &&
           ((EnrichedMarkdownInternalText *)view).textView == textView;
  }];
  if (leaf != NSNotFound && self.onTextPress)
    self.onTextPress((NSInteger)leaf, (NSInteger)index);
}
#endif

@end
