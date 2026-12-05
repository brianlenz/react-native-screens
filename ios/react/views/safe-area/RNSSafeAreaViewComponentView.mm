// Implementation adapted from `react-native-safe-area-context`:
// https://github.com/AppAndFlow/react-native-safe-area-context/tree/v5.6.1

#import "RNSSafeAreaViewComponentView.h"
#import "RNSSafeAreaProviding.h"
#import "RNSSafeAreaViewNotifications.h"

#import <react/renderer/components/rnscreens/ComponentDescriptors.h>
#import <react/renderer/components/rnscreens/Props.h>
#import <react/renderer/components/rnscreens/RNSSafeAreaViewComponentDescriptor.h>
#import <react/renderer/components/rnscreens/RNSSafeAreaViewState.h>

namespace react = facebook::react;

#pragma mark - View implementation

@implementation RNSSafeAreaViewComponentView {
  facebook::react::RNSSafeAreaViewShadowNode::ConcreteState::Shared _state;
  UIEdgeInsets _currentSafeAreaInsets;
  __weak UIView<RNSSafeAreaProviding> *_Nullable _providerView;
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    [self initState];
  }
  return self;
}

- (void)initState
{
  static const auto defaultProps = std::make_shared<const react::RNSSafeAreaViewProps>();
  _props = defaultProps;
}

- (void)didMoveToWindow
{
  UIView *previousProviderView = _providerView;

  if (self.window != nil) {
    _providerView = [self findNearestAncestorProvider];
    [self updateStateIfNeeded];
  } else {
    _providerView = nil;
  }

  if (previousProviderView != _providerView) {
    if (previousProviderView != nil) {
      [NSNotificationCenter.defaultCenter removeObserver:self name:RNSSafeAreaDidChange object:previousProviderView];
    }
    // #5473 REPRO ONLY: simulate the provider's single RNSSafeAreaDidChange
    // notification being missed. With this, the view keeps the zero insets it
    // read in didMoveToWindow and never recovers.
    if (NO && _providerView != nil) {
      [NSNotificationCenter.defaultCenter addObserver:self
                                             selector:@selector(safeAreaProviderInsetsDidChange:)
                                                 name:RNSSafeAreaDidChange
                                               object:_providerView];
    }
  }
}

- (UIView<RNSSafeAreaProviding> *_Nullable)findNearestAncestorProvider
{
  UIView *current = self.superview;
  while (current != nil) {
    if ([current respondsToSelector:@selector(providerSafeAreaInsets)]) {
      return static_cast<UIView<RNSSafeAreaProviding> *>(current);
    }
    current = current.superview;
  }
  return nil;
}

- (void)safeAreaProviderInsetsDidChange:(NSNotification *)notification
{
  [self updateStateIfNeeded];
}

// didMoveToWindow can run before the provider has been laid out (reading
// zero insets), after which recovery depends solely on the provider's
// RNSSafeAreaDidChange notification. Re-validate on every layout pass, as
// react-native-safe-area-context does, so a missed notification or a dropped
// state commit self-corrects instead of leaving stale insets on screen.
- (void)layoutSubviews
{
  [super layoutSubviews];
  [self updateStateIfNeeded];
}

- (BOOL)isCommittedStateEqualToInsets:(UIEdgeInsets)insets
{
  if (!_state) {
    return YES;
  }

  // The committed state stores floats, so compare with a tolerance to
  // avoid re-committing forever over float/CGFloat rounding differences.
  const auto &committed = _state->getData().insets;
  const BOOL isRTL = _layoutMetrics.layoutDirection == facebook::react::LayoutDirection::RightToLeft;
  const CGFloat startInset = isRTL ? insets.right : insets.left;
  const CGFloat endInset = isRTL ? insets.left : insets.right;
  const CGFloat threshold = 0.01;
  return fabs(committed.top - insets.top) < threshold && fabs(committed.bottom - insets.bottom) < threshold &&
      fabs(committed.start - startInset) < threshold && fabs(committed.end - endInset) < threshold;
}

- (void)updateStateIfNeeded
{
  if (_providerView == nil) {
    return;
  }

  UIEdgeInsets safeAreaInsets = _providerView.providerSafeAreaInsets;

  if (UIEdgeInsetsEqualToEdgeInsets(safeAreaInsets, _currentSafeAreaInsets) &&
      [self isCommittedStateEqualToInsets:safeAreaInsets]) {
    return;
  }

  _currentSafeAreaInsets = safeAreaInsets;
  [self updateState];
}

- (void)updateState
{
  using facebook::react::RNSSafeAreaViewShadowNode;

  if (!_state) {
    return;
  }

  const BOOL isRTL = _layoutMetrics.layoutDirection == react::LayoutDirection::RightToLeft;
  const CGFloat startInset = isRTL ? _currentSafeAreaInsets.right : _currentSafeAreaInsets.left;
  const CGFloat endInset = isRTL ? _currentSafeAreaInsets.left : _currentSafeAreaInsets.right;

  auto newData = react::RNSSafeAreaViewState{react::RNSSafeAreaViewInsets{
                                                 .top = static_cast<float>(_currentSafeAreaInsets.top),
                                                 .bottom = static_cast<float>(_currentSafeAreaInsets.bottom),
                                                 .start = static_cast<float>(startInset),
                                                 .end = static_cast<float>(endInset),
                                             },
                                             static_cast<bool>(isRTL)};
  _state->updateState(std::move(newData), facebook::react::EventQueue::UpdateMode::unstable_Immediate);
}

#pragma mark - RCTComponentViewProtocol

+ (react::ComponentDescriptorProvider)componentDescriptorProvider
{
  return react::concreteComponentDescriptorProvider<react::RNSSafeAreaViewComponentDescriptor>();
}

- (void)updateState:(facebook::react::State::Shared const &)state
           oldState:(facebook::react::State::Shared const &)oldState
{
  using facebook::react::RNSSafeAreaViewShadowNode;
  _state = std::static_pointer_cast<RNSSafeAreaViewShadowNode::ConcreteState const>(state);
}

- (void)updateLayoutMetrics:(const react::LayoutMetrics &)layoutMetrics
           oldLayoutMetrics:(const react::LayoutMetrics &)oldLayoutMetrics
{
  [super updateLayoutMetrics:layoutMetrics oldLayoutMetrics:oldLayoutMetrics];

  if (layoutMetrics.layoutDirection != oldLayoutMetrics.layoutDirection &&
      (_currentSafeAreaInsets.left != 0 || _currentSafeAreaInsets.right != 0)) {
    [self updateState];
  }
}

- (void)finalizeUpdates:(RNComponentViewUpdateMask)updateMask
{
  [super finalizeUpdates:updateMask];

  if (updateMask & RNComponentViewUpdateMaskProps) {
    [self updateStateIfNeeded];
  }
}

- (void)prepareForRecycle
{
  [super prepareForRecycle];

  [NSNotificationCenter.defaultCenter removeObserver:self];
  _state.reset();
  _providerView = nil;
  _currentSafeAreaInsets = UIEdgeInsetsZero;
}

#pragma mark - Dynamic frameworks support

// Needed because of this: https://github.com/facebook/react-native/pull/37274
#ifdef RCT_DYNAMIC_FRAMEWORKS
+ (void)load
{
  [super load];
}
#endif // RCT_DYNAMIC_FRAMEWORKS

@end

#pragma mark - View class exposure

Class<RCTComponentViewProtocol> RNSSafeAreaView(void)
{
  return RNSSafeAreaViewComponentView.class;
}
