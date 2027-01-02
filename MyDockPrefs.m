
// MyDock preference pane 2.9.27 DIAG: so do layout tren man hinh.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#include <math.h>
#import <objc/runtime.h>

typedef NSInteger PSCellType;
enum { PSGroupCell = 0, PSSliderCell = 5, PSSwitchCell = 6,
       PSStaticTextCell = 7, PSButtonCell = 13 };

@interface PSSpecifier : NSObject
+ (instancetype)preferenceSpecifierNamed:(NSString *)name target:(id)target set:(SEL)set get:(SEL)get detail:(Class)detail cell:(PSCellType)cell edit:(Class)edit;
+ (instancetype)emptyGroupSpecifier;
- (void)setProperty:(id)property forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
@property (nonatomic) SEL buttonAction;
@property (nonatomic, retain) id target;
@property (nonatomic, retain) NSString *name;
@end

@interface PSListController : UIViewController
@property (nonatomic, retain) UITableView *tableView;
- (void)reloadSpecifiers;
@end

static NSString *md_prefsPath = @"/var/mobile/Library/Preferences/com.mui.mydock.plist";
// key, name, default order, symbol
static NSArray *md_buttons(void) {
    return @[
        @[@"undo", @"Undo", @1, @"arrow.uturn.backward"],
        @[@"copy", @"Copy", @2, @"doc.on.doc"],
        @[@"selectall", @"Select All", @3, @"selection.pin.in.out"],
        @[@"paste", @"Dán", @4, @"doc.on.clipboard"],
        @[@"translate", @"Dịch", @5, @"character.bubble"],
        @[@"quote", @"Trích dẫn", @6, @"quote.opening"],
        @[@"dismiss", @"Ẩn bàn phím", @7, @"keyboard.chevron.compact.down"],
    ];
}
static NSMutableDictionary *md_readPrefs(void) {
    return [NSMutableDictionary dictionaryWithContentsOfFile:md_prefsPath]
        ?: [NSMutableDictionary dictionary];
}
static NSInteger md_orderOf(NSDictionary *prefs, NSArray *b) {
    id v = prefs[[@"order_" stringByAppendingString:b[0]]];
    return v ? [v integerValue] : [b[2] integerValue];
}
static void md_postReload(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mui.mydock/reload"), NULL, NULL, YES);
}

@interface MyDockPrefsController : PSListController
@property (nonatomic, retain) UITextField *md_field;
@property (nonatomic, retain) UIView *md_header;
@property (nonatomic, retain) UIView *md_iconRow;
@property (nonatomic, retain) UILabel *md_title;
@property (nonatomic, retain) UILabel *md_hint;
@property (nonatomic, retain) UIButton *md_showBtn;
@property (nonatomic, retain) NSMutableArray *md_iconOrder; // keys in order
@property (nonatomic, retain) NSMutableDictionary *md_iconViews; // key -> UIButton
@property (nonatomic, retain) NSString *md_selectedKey;
@property (nonatomic, retain) NSString *md_dragKey;
@property (nonatomic) CGFloat md_baseInsetTop;
@property (nonatomic) CGFloat md_baseIndicatorTop;
@property (nonatomic) BOOL md_insetStored;
@end

@implementation MyDockPrefsController

- (NSArray *)sortedButtons:(NSDictionary *)prefs {
    return [md_buttons() sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSInteger oa = md_orderOf(prefs, a), ob = md_orderOf(prefs, b);
        if (oa != ob) return oa < ob ? NSOrderedAscending : NSOrderedDescending;
        return [a[2] compare:b[2]];
    }];
}
- (void)saveOrder {
    NSMutableDictionary *prefs = md_readPrefs();
    for (NSInteger i = 0; i < (NSInteger)self.md_iconOrder.count; i++) {
        prefs[[@"order_" stringByAppendingString:self.md_iconOrder[i]]] = @(i + 1);
    }
    [prefs writeToFile:md_prefsPath atomically:YES];
    md_postReload();
}
- (void)layoutIconsAnimated:(BOOL)animated {
    if (!self.md_iconRow) return;
    // Never trust md_iconRow.bounds: it can be stale (~420) from the
    // initial build width, shifting icons right. Derive from the
    // current header/window width and reset the row frame here.
    CGFloat w = MAX([self md_headerWidth] - 32, 0);
    self.md_iconRow.frame = CGRectMake(16, 38, w, 56);
    CGFloat slot = w / 7.0;
    void (^apply)(void) = ^{
        for (NSInteger i = 0; i < (NSInteger)self.md_iconOrder.count; i++) {
            UIButton *btn = self.md_iconViews[self.md_iconOrder[i]];
            if (!btn || [self.md_dragKey isEqualToString:self.md_iconOrder[i]]) continue;
            btn.frame = CGRectMake(slot * i, 6, slot, 44);
            btn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
            btn.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        }
    };
    if (animated) [UIView animateWithDuration:0.18 animations:apply];
    else apply();
}
- (void)refreshIconStates {
    NSDictionary *prefs = md_readPrefs();
    for (NSString *key in self.md_iconViews) {
        UIButton *btn = self.md_iconViews[key];
        id en = prefs[[@"enabled_" stringByAppendingString:key]];
        BOOL enabled = en ? [en boolValue] : YES;
        btn.alpha = enabled ? 1.0 : 0.3;
        btn.backgroundColor = [key isEqualToString:self.md_selectedKey]
            ? [[UIColor systemBlueColor] colorWithAlphaComponent:0.25]
            : [UIColor secondarySystemBackgroundColor];
    }
}

- (UITableView *)md_findTableIn:(UIView *)v {
    if ([v isKindOfClass:[UITableView class]]) return (UITableView *)v;
    for (UIView *sub in v.subviews) {
        UITableView *found = [self md_findTableIn:sub];
        if (found) return found;
    }
    return nil;
}
- (UITableView *)md_table {
    UITableView *table = nil;
    @try {
        if ([self respondsToSelector:@selector(tableView)]) table = [self tableView];
        if (!table) table = [self valueForKey:@"tableView"];
    } @catch (NSException *e) {}
    if (!table && self.isViewLoaded) table = [self md_findTableIn:self.view];
    return table;
}

- (UIWindow *)md_window {
    UIWindow *win = self.view.window;
    if (!win) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        win = [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
    }
    return win;
}
- (CGFloat)md_headerWidth {
    UIWindow *win = [self md_window];
    CGFloat w = win ? win.bounds.size.width : 0;
    if (w <= 0) w = [UIScreen mainScreen].bounds.size.width;
    if (w <= 0) w = self.view.bounds.size.width;
    return MAX(w, 0);
}
- (void)md_layoutHeaderContent {
    if (!self.md_header) return;
    CGFloat width = self.md_header.bounds.size.width;
    if (width <= 0) width = [self md_headerWidth];
    CGFloat inner = MAX(width - 32, 0);
    self.md_title.frame = CGRectMake(16, 10, inner, 22);
    self.md_iconRow.frame = CGRectMake(16, 38, inner, 56);
    CGFloat btnW = 110;
    self.md_field.frame = CGRectMake(16, 106, MAX(inner - btnW - 8, 0), 40);
    self.md_showBtn.frame = CGRectMake(16 + inner - btnW, 106, btnW, 40);
    self.md_hint.frame = CGRectMake(16, 152, inner, 30);
    [self layoutIconsAnimated:NO];
}
- (void)md_updateDiag {
    // 2.9.27 DIAG: show measured layout values in the hint label.
    if (!self.md_hint) return;
    UIWindow *win = [self md_window];
    UIButton *first = self.md_iconOrder.count
        ? self.md_iconViews[self.md_iconOrder.firstObject] : nil;
    UIButton *last = self.md_iconOrder.count
        ? self.md_iconViews[self.md_iconOrder.lastObject] : nil;
    self.md_hint.numberOfLines = 0;
    self.md_hint.font = [UIFont systemFontOfSize:10];
    self.md_hint.text = [NSString stringWithFormat:
        @"DIAG winW=%.1f viewW=%.1f hdr x=%.1f w=%.1f row x=%.1f w=%.1f "
         "btn1 x=%.1f w=%.1f btn7 x=%.1f w=%.1f safe L=%.1f R=%.1f",
        win ? win.bounds.size.width : 0,
        self.view.bounds.size.width,
        self.md_header.frame.origin.x, self.md_header.frame.size.width,
        self.md_iconRow.frame.origin.x, self.md_iconRow.frame.size.width,
        first.frame.origin.x, first.frame.size.width,
        last.frame.origin.x, last.frame.size.width,
        self.view.safeAreaInsets.left, self.view.safeAreaInsets.right];
}
- (void)md_pinHeader {
    if (!self.md_header || !self.isViewLoaded) return;
    if (self.md_header.superview != self.view) [self.view addSubview:self.md_header];
    CGFloat width = [self md_headerWidth];
    UIWindow *win = [self md_window];
    CGPoint origin = CGPointMake(0, self.view.safeAreaInsets.top);
    if (win) {
        // Header must span the full window width even if the controller
        // view itself is offset/narrower: convert window (0, safeTop)
        // into controller-view coordinates for the frame origin.
        CGFloat safeTop = [self.view convertPoint:CGPointZero toView:win].y
            + self.view.safeAreaInsets.top;
        origin = [self.view convertPoint:CGPointMake(0, safeTop) fromView:win];
    }
    self.md_header.frame = CGRectMake(origin.x, origin.y, width, 190);
    [self md_layoutHeaderContent];
    [self md_updateDiag];
    self.md_header.backgroundColor = [UIColor systemGroupedBackgroundColor];
    [self.view bringSubviewToFront:self.md_header];
    UITableView *table = [self md_table];
    if (table) {
        if (!self.md_insetStored) {
            self.md_baseInsetTop = table.contentInset.top;
            self.md_baseIndicatorTop = table.scrollIndicatorInsets.top;
            self.md_insetStored = YES;
        }
        UIEdgeInsets ci = table.contentInset;
        ci.top = self.md_baseInsetTop + 190;
        table.contentInset = ci;
        UIEdgeInsets si = table.scrollIndicatorInsets;
        si.top = self.md_baseIndicatorTop + 190;
        table.scrollIndicatorInsets = si;
    }
}
- (void)buildHeaderIfNeeded {
    @try {
        if (self.md_header) {
            [self md_pinHeader];
            [self layoutIconsAnimated:NO];
            [self refreshIconStates];
            return;
        }
        CGFloat width = self.view.bounds.size.width;
        UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 190)];

        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 10, width - 32, 22)];
        title.text = @"Thứ tự nút — giữ và kéo icon, hoặc chạm 2 icon để hoán đổi";
        title.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        title.numberOfLines = 2;
        title.autoresizingMask = UIViewAutoresizingNone;
        [header addSubview:title];
        self.md_title = title;

        UIView *row = [[UIView alloc] initWithFrame:CGRectMake(16, 38, width - 32, 56)];
        row.backgroundColor = [UIColor secondarySystemBackgroundColor];
        row.layer.cornerRadius = 12;
        row.autoresizingMask = UIViewAutoresizingNone;
        row.clipsToBounds = YES;
        [header addSubview:row];
        self.md_iconRow = row;

        NSDictionary *prefs = md_readPrefs();
        self.md_iconOrder = [NSMutableArray array];
        self.md_iconViews = [NSMutableDictionary dictionary];
        for (NSArray *b in [self sortedButtons:prefs]) {
            NSString *key = b[0];
            [self.md_iconOrder addObject:key];
            UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
            btn.frame = CGRectMake(0, 6, 44, 44);
            btn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
            btn.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
            btn.imageView.contentMode = UIViewContentModeCenter;
            btn.layer.cornerRadius = 10;
            UIImage *img = [UIImage systemImageNamed:b[3]
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular]];
            if (img) [btn setImage:img forState:UIControlStateNormal];
            else [btn setTitle:[b[1] substringToIndex:1] forState:UIControlStateNormal];
            btn.tintColor = [UIColor labelColor];
            btn.accessibilityLabel = b[1];
            objc_setAssociatedObject(btn, "md_key", key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [btn addTarget:self action:@selector(iconTapped:) forControlEvents:UIControlEventTouchUpInside];
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
                initWithTarget:self action:@selector(iconDragged:)];
            lp.minimumPressDuration = 0.25;
            [btn addGestureRecognizer:lp];
            [row addSubview:btn];
            self.md_iconViews[key] = btn;
        }

        UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(16, 106, width - 32 - 118, 40)];
        field.placeholder = @"Chạm vào đây để hiện bàn phím xem trước";
        field.borderStyle = UITextBorderStyleRoundedRect;
        field.autoresizingMask = UIViewAutoresizingNone;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        [header addSubview:field];
        self.md_field = field;

        UIButton *showBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        showBtn.frame = CGRectMake(width - 16 - 110, 106, 110, 40);
        showBtn.autoresizingMask = UIViewAutoresizingNone;
        [showBtn setTitle:@"Hiện bàn phím" forState:UIControlStateNormal];
        showBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        showBtn.backgroundColor = [UIColor systemBlueColor];
        [showBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        showBtn.layer.cornerRadius = 10;
        [showBtn addTarget:self action:@selector(showKeyboard) forControlEvents:UIControlEventTouchUpInside];
        [header addSubview:showBtn];
        self.md_showBtn = showBtn;

        UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(16, 152, width - 32, 30)];
        hint.text = @"Chỉnh thanh trượt bên dưới rồi bấm Hiện bàn phím để xem hàng nút.";
        hint.font = [UIFont systemFontOfSize:12];
        hint.textColor = [UIColor secondaryLabelColor];
        hint.numberOfLines = 2;
        hint.autoresizingMask = UIViewAutoresizingNone;
        [header addSubview:hint];
        self.md_hint = hint;

        header.tag = 29122;
        self.md_header = header;
        [self md_pinHeader];
        [self layoutIconsAnimated:NO];
        [self refreshIconStates];
    } @catch (NSException *e) {}
}
- (void)viewDidLoad { [super viewDidLoad]; [self buildHeaderIfNeeded]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self buildHeaderIfNeeded];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self buildHeaderIfNeeded];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.md_header) [self md_pinHeader];
    [self layoutIconsAnimated:NO];
}
- (void)showKeyboard {
    [self buildHeaderIfNeeded];
    [self.md_field becomeFirstResponder];
}
- (void)iconTapped:(UIButton *)btn {
    NSString *key = objc_getAssociatedObject(btn, "md_key");
    if (!key) return;
    if (!self.md_selectedKey) {
        self.md_selectedKey = key;
    } else if ([self.md_selectedKey isEqualToString:key]) {
        self.md_selectedKey = nil;
    } else {
        NSInteger a = [self.md_iconOrder indexOfObject:self.md_selectedKey];
        NSInteger b = [self.md_iconOrder indexOfObject:key];
        if (a != NSNotFound && b != NSNotFound) {
            [self.md_iconOrder exchangeObjectAtIndex:a withObjectAtIndex:b];
            [self saveOrder];
        }
        self.md_selectedKey = nil;
        [self layoutIconsAnimated:YES];
    }
    [self refreshIconStates];
}
- (void)iconDragged:(UILongPressGestureRecognizer *)gr {
    UIButton *btn = (UIButton *)gr.view;
    NSString *key = objc_getAssociatedObject(btn, "md_key");
    if (!key || !self.md_iconRow) return;
    CGFloat w = MAX([self md_headerWidth] - 32, 0);
    CGFloat slot = w / 7.0;
    if (gr.state == UIGestureRecognizerStateBegan) {
        self.md_dragKey = key;
        self.md_selectedKey = nil;
        [self.md_iconRow bringSubviewToFront:btn];
        btn.transform = CGAffineTransformMakeScale(1.25, 1.25);
        [self refreshIconStates];
    } else if (gr.state == UIGestureRecognizerStateChanged) {
        CGPoint p = [gr locationInView:self.md_iconRow];
        CGFloat x = MAX(slot / 2, MIN(w - slot / 2, p.x));
        btn.center = CGPointMake(x, 28);
        NSInteger target = (NSInteger)floor(x / slot);
        target = MAX(0, MIN(6, target));
        NSInteger cur = [self.md_iconOrder indexOfObject:key];
        if (cur != NSNotFound && target != cur) {
            [self.md_iconOrder removeObjectAtIndex:cur];
            [self.md_iconOrder insertObject:key atIndex:target];
            [self layoutIconsAnimated:YES];
        }
    } else if (gr.state == UIGestureRecognizerStateEnded ||
               gr.state == UIGestureRecognizerStateCancelled ||
               gr.state == UIGestureRecognizerStateFailed) {
        btn.transform = CGAffineTransformIdentity;
        self.md_dragKey = nil;
        [self saveOrder];
        [self layoutIconsAnimated:YES];
        [self refreshIconStates];
    }
}
- (PSSpecifier *)baseSpecifierNamed:(NSString *)name key:(NSString *)key cell:(PSCellType)cell def:(id)def {
    PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:name target:self
        set:@selector(setPreferenceValue:specifier:) get:@selector(readPreferenceValue:)
        detail:nil cell:cell edit:nil];
    [s setProperty:@"com.mui.mydock" forKey:@"defaults"];
    [s setProperty:key forKey:@"key"];
    [s setProperty:def forKey:@"default"];
    [s setProperty:@"com.mui.mydock/reload" forKey:@"PostNotification"];
    return s;
}
- (PSSpecifier *)labelRow:(NSString *)text {
    return [PSSpecifier preferenceSpecifierNamed:text target:self
        set:nil get:nil detail:nil cell:PSStaticTextCell edit:nil];
}
- (PSSpecifier *)sliderNamed:(NSString *)name key:(NSString *)key min:(double)min max:(double)max def:(double)def {
    PSSpecifier *s = [self baseSpecifierNamed:name key:key cell:PSSliderCell def:@(def)];
    [s setProperty:@(min) forKey:@"min"];
    [s setProperty:@(max) forKey:@"max"];
    [s setProperty:@YES forKey:@"showValue"];
    return s;
}
- (NSArray *)specifiers {
    NSMutableArray *specs = [NSMutableArray array];
    PSSpecifier *g1 = [PSSpecifier emptyGroupSpecifier];
    [g1 setProperty:@"Chỉnh hàng nút" forKey:@"label"];
    [specs addObject:g1];
    [specs addObject:[self labelRow:@"Độ cao hàng nút (kéo phải = thấp xuống)"]];
    [specs addObject:[self sliderNamed:@"Độ cao hàng nút" key:@"rowOffset" min:-60 max:-10 def:-35]];
    [specs addObject:[self labelRow:@"Giãn cách icon"]];
    [specs addObject:[self sliderNamed:@"Giãn cách icon" key:@"spacerWidth" min:4 max:28 def:16]];
    [specs addObject:[self labelRow:@"Kích thước icon"]];
    [specs addObject:[self sliderNamed:@"Kích thước icon" key:@"iconScale" min:0.5 max:1.2 def:0.8]];

    PSSpecifier *g2 = [PSSpecifier emptyGroupSpecifier];
    [g2 setProperty:@"Thứ tự nút" forKey:@"label"];
    [specs addObject:g2];
    [specs addObject:[self labelRow:@"Giữ và kéo icon ở trên để đảo vị trí, hoặc chạm 2 icon để hoán đổi"]];

    PSSpecifier *g3 = [PSSpecifier emptyGroupSpecifier];
    [g3 setProperty:@"Bật/tắt nút" forKey:@"label"];
    [specs addObject:g3];
    for (NSArray *b in md_buttons()) {
        [specs addObject:[self baseSpecifierNamed:b[1]
            key:[@"enabled_" stringByAppendingString:b[0]] cell:PSSwitchCell def:@YES]];
    }
    PSSpecifier *g4 = [PSSpecifier emptyGroupSpecifier];
    [specs addObject:g4];
    PSSpecifier *reset = [PSSpecifier preferenceSpecifierNamed:@"Đặt lại mặc định" target:self
        set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
    reset.buttonAction = @selector(resetPrefs);
    [reset setProperty:@"resetPrefs" forKey:@"action"];
    [specs addObject:reset];

    @try { [self setValue:specs forKey:@"_specifiers"]; } @catch (NSException *e) {}
    return specs;
}
- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:md_prefsPath];
    id value = prefs[key];
    return value ?: [specifier propertyForKey:@"default"];
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    NSMutableDictionary *prefs = md_readPrefs();
    prefs[key] = value;
    [prefs writeToFile:md_prefsPath atomically:YES];
    md_postReload();
    if ([key hasPrefix:@"enabled_"]) [self refreshIconStates];
}
- (void)resetPrefs {
    [[NSFileManager defaultManager] removeItemAtPath:md_prefsPath error:nil];
    md_postReload();
    [self.md_header removeFromSuperview];
    self.md_header = nil;
    self.md_selectedKey = nil;
    @try { [self setValue:nil forKey:@"_specifiers"]; } @catch (NSException *e) {}
    if ([self respondsToSelector:@selector(reloadSpecifiers)]) [self reloadSpecifiers];
    [self buildHeaderIfNeeded];
}
@end
