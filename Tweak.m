// FBQuickTweak - nút nổi: tự cuộn + (tuỳ chọn) tự Like, có giới hạn.
// Thao tác: chạm nút = bật/tắt cuộn | nhấn giữ = bật/tắt tự Like | kéo = di chuyển nút.
#import <UIKit/UIKit.h>

// ===== Cấu hình =====
static const NSTimeInterval kMinDelay = 4.0;      // giây giữa các lần cuộn (ngẫu nhiên min..max)
static const NSTimeInterval kMaxDelay = 9.0;
static const double         kLikeChance = 0.35;   // xác suất thử Like sau mỗi lần cuộn
static const NSInteger      kDailyLikeLimit = 40; // tối đa Like mỗi ngày

static double Rand01(void) { return arc4random_uniform(10000) / 10000.0; }

#pragma mark - Helpers

static UIWindow *HostWindow(void) {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        if (sc.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) return w;
    }
    return nil;
}

static void CollectViews(UIView *v, NSMutableArray<UIView *> *out) {
    if (v.hidden || v.alpha < 0.01) return;
    [out addObject:v];
    for (UIView *s in v.subviews) CollectViews(s, out);
}

// Chọn scroll view dọc lớn nhất đang hiển thị (thường là feed / Reels)
static UIScrollView *BestScrollView(UIWindow *win) {
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CollectViews(win, all);
    UIScrollView *best = nil; CGFloat bestArea = 0;
    for (UIView *v in all) {
        if (![v isKindOfClass:UIScrollView.class]) continue;
        UIScrollView *sv = (UIScrollView *)v;
        if (!sv.scrollEnabled) continue;
        if (sv.contentSize.height < sv.bounds.size.height * 1.2) continue;   // phải cuộn dọc được
        if (sv.contentSize.width > sv.bounds.size.width * 1.1) continue;     // bỏ carousel ngang
        CGRect r = CGRectIntersection([sv convertRect:sv.bounds toView:win], win.bounds);
        CGFloat area = r.size.width * r.size.height;
        if (area > bestArea) { bestArea = area; best = sv; }
    }
    return best;
}

static NSString *TodayKey(void) {
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyyMMdd";
    return [f stringFromDate:NSDate.date];
}
static NSInteger LikesToday(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if (![[d stringForKey:@"fbq.day"] isEqualToString:TodayKey()]) {
        [d setObject:TodayKey() forKey:@"fbq.day"]; [d setInteger:0 forKey:@"fbq.likes"];
    }
    return [d integerForKey:@"fbq.likes"];
}
static void BumpLikes(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setInteger:LikesToday() + 1 forKey:@"fbq.likes"];
}

#pragma mark - Controller

@interface FBQController : NSObject
@property (nonatomic) BOOL running, likeMode;
@property (nonatomic) NSUInteger generation;
@property (nonatomic, strong) UIButton *button;
+ (instancetype)shared;
- (void)install;
@end

@implementation FBQController

+ (instancetype)shared {
    static FBQController *c; static dispatch_once_t t;
    dispatch_once(&t, ^{ c = [FBQController new]; });
    return c;
}

- (void)install {
    // Giữ nút luôn nằm trên cùng trong window hiện tại
    [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t) {
        UIWindow *w = HostWindow(); if (!w) return;
        if (!self.button) [self buildButton];
        if (self.button.superview != w) [w addSubview:self.button];
        [w bringSubviewToFront:self.button];
    }];
}

- (void)buildButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(UIScreen.mainScreen.bounds.size.width - 64, 220, 48, 48);
    b.layer.cornerRadius = 24;
    b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    b.titleLabel.font = [UIFont systemFontOfSize:20];
    [b addTarget:self action:@selector(onTap) forControlEvents:UIControlEventTouchUpInside];
    [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onLong:)]];
    [b addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)]];
    self.button = b;
    [self refreshTitle];
}

- (void)refreshTitle {
    NSString *t = self.running ? @"⏸" : @"▶︎";
    if (self.likeMode) t = [t stringByAppendingString:@"♥"];
    [self.button setTitle:t forState:UIControlStateNormal];
    self.button.titleLabel.font = [UIFont systemFontOfSize:self.likeMode ? 16 : 20];
}

- (void)onTap {
    self.running = !self.running;
    self.generation++;
    [self refreshTitle];
    if (self.running) [self scheduleNext];
}

- (void)onLong:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    self.likeMode = !self.likeMode;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [self refreshTitle];
}

- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *v = g.view; CGPoint p = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + p.x, v.center.y + p.y);
    [g setTranslation:CGPointZero inView:v.superview];
}

#pragma mark Loop

- (void)scheduleNext {
    if (!self.running) return;
    NSUInteger gen = self.generation;
    NSTimeInterval d = kMinDelay + (kMaxDelay - kMinDelay) * Rand01();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.running || gen != self.generation) return;
        [self tick];
        [self scheduleNext];
    });
}

- (void)tick {
    UIWindow *win = HostWindow(); if (!win) return;
    UIScrollView *sv = BestScrollView(win); if (!sv) return;
    if (sv.isTracking || sv.isDragging || sv.isDecelerating) return;   // người dùng đang cuộn tay -> bỏ qua

    CGFloat h = sv.bounds.size.height;
    CGFloat step = sv.isPagingEnabled ? h : h * (0.6 + 0.3 * Rand01());
    CGFloat maxY = sv.contentSize.height + sv.adjustedContentInset.bottom - h;
    CGFloat y = MIN(sv.contentOffset.y + step, maxY);
    if (y <= sv.contentOffset.y + 1) return;                            // đã tới cuối

    [UIView animateWithDuration:0.6 delay:0 options:UIViewAnimationOptionCurveEaseInOut
                     animations:^{ sv.contentOffset = CGPointMake(sv.contentOffset.x, y); }
                     completion:nil];

    if (self.likeMode && Rand01() < kLikeChance && LikesToday() < kDailyLikeLimit) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.9 + Rand01()) * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ if (self.running) [self tryLike]; });
    }
}

#pragma mark Like

- (void)tryLike {
    UIWindow *win = HostWindow(); if (!win) return;
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    CollectViews(win, all);

    CGRect zone = CGRectInset(win.bounds, 0, 110);                      // tránh thanh trên/dưới
    UIView *best = nil; CGFloat bestDist = CGFLOAT_MAX;
    for (UIView *v in all) {
        if (v == self.button || !v.isAccessibilityElement) continue;
        NSString *l = v.accessibilityLabel.lowercaseString; if (!l.length) continue;
        BOOL like = [l hasPrefix:@"like"] || [l hasPrefix:@"thích"];
        if (!like || [l hasPrefix:@"liked"] || [l hasPrefix:@"unlike"]) continue;
        if (v.accessibilityTraits & UIAccessibilityTraitSelected) continue; // đã Like rồi
        CGRect r = [v convertRect:v.bounds toView:win];
        CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        if (!CGRectContainsPoint(zone, c)) continue;
        CGFloat dist = fabs(c.y - CGRectGetMidY(win.bounds));
        if (dist < bestDist) { bestDist = dist; best = v; }
    }
    if (!best) { NSLog(@"[FBQ] không tìm thấy nút Like"); return; }

    BOOL ok = [best accessibilityActivate];
    if (!ok && [best isKindOfClass:UIControl.class])
        { [(UIControl *)best sendActionsForControlEvents:UIControlEventTouchUpInside]; ok = YES; }
    NSLog(@"[FBQ] like fired=%d on %@", ok, best);
    if (ok) BumpLikes();
}

@end

#pragma mark - Entry

__attribute__((constructor)) static void FBQInit(void) {
    __block id obs = [NSNotificationCenter.defaultCenter
        addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            [NSNotificationCenter.defaultCenter removeObserver:obs];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                [[FBQController shared] install];
            });
        }];
}
