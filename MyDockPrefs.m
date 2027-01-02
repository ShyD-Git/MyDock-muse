// MyDock preference pane 2.9.20: nhan ro rang, dao vi tri len/xuong,
// khung cham de hien ban phim xem truoc.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#include <math.h>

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
static NSArray *md_buttons(void) {
    return @[
        @[@"undo", @"Undo", @1], @[@"copy", @"Copy", @2],
        @[@"selectall", @"Select All", @3], @[@"paste", @"Dán", @4],
        @[@"translate", @"Dịch", @5], @[@"quote", @"Trích dẫn", @6],
        @[@"dismiss", @"Ẩn bàn phím", @7],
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
@end

@implementation MyDockPrefsController
- (void)viewDidLoad {
    [super viewDidLoad];
    @try {
        UITableView *table = nil;
        if ([self respondsToSelector:@selector(tableView)]) table = [self tableView];
        if (!table) table = [self valueForKey:@"tableView"];
        if (table && !table.tableHeaderView) {
            UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, 64)];
            UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(16, 12, table.bounds.size.width - 32, 40)];
            field.placeholder = @"Chạm vào đây để hiện bàn phím xem trước";
            field.borderStyle = UITextBorderStyleRoundedRect;
            field.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            field.clearButtonMode = UITextFieldViewModeWhileEditing;
            [header addSubview:field];
            table.tableHeaderView = header;
        }
    } @catch (NSException *e) {}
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
    PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:text target:self
        set:nil get:nil detail:nil cell:PSStaticTextCell edit:nil];
    return s;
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
    NSDictionary *prefs = md_readPrefs();

    PSSpecifier *g1 = [PSSpecifier emptyGroupSpecifier];
    [g1 setProperty:@"Chỉnh hàng nút" forKey:@"label"];
    [specs addObject:g1];
    [specs addObject:[self labelRow:@"Độ cao hàng nút (kéo phải = thấp xuống)"]];
    [specs addObject:[self sliderNamed:@"Độ cao hàng nút" key:@"rowOffset" min:-60 max:-10 def:-35]];
    [specs addObject:[self labelRow:@"Giãn cách icon"]];
    [specs addObject:[self sliderNamed:@"Giãn cách icon" key:@"spacerWidth" min:4 max:28 def:16]];
    [specs addObject:[self labelRow:@"Kích thước icon"]];
    [specs addObject:[self sliderNamed:@"Kích thước icon" key:@"iconScale" min:0.5 max:1.2 def:0.8]];

    NSArray *buttons = md_buttons();
    NSArray *sorted = [buttons sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSInteger oa = md_orderOf(prefs, a), ob = md_orderOf(prefs, b);
        if (oa != ob) return oa < ob ? NSOrderedAscending : NSOrderedDescending;
        return [a[2] compare:b[2]];
    }];
    PSSpecifier *g2 = [PSSpecifier emptyGroupSpecifier];
    [g2 setProperty:@"Thứ tự nút — bấm ▲ ▼ để đảo vị trí" forKey:@"label"];
    [specs addObject:g2];
    NSInteger pos = 1;
    for (NSArray *b in sorted) {
        [specs addObject:[self labelRow:[NSString stringWithFormat:@"%ld. %@", (long)pos, b[1]]]];
        if (pos > 1) {
            NSString *sel = [NSString stringWithFormat:@"moveUp_%@", b[0]];
            PSSpecifier *up = [PSSpecifier preferenceSpecifierNamed:@"▲ Lên" target:self
                set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
            up.buttonAction = NSSelectorFromString(sel);
            [up setProperty:sel forKey:@"action"];
            [specs addObject:up];
        }
        if (pos < (NSInteger)sorted.count) {
            NSString *sel = [NSString stringWithFormat:@"moveDown_%@", b[0]];
            PSSpecifier *down = [PSSpecifier preferenceSpecifierNamed:@"▼ Xuống" target:self
                set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
            down.buttonAction = NSSelectorFromString(sel);
            [down setProperty:sel forKey:@"action"];
            [specs addObject:down];
        }
        pos++;
    }

    PSSpecifier *g3 = [PSSpecifier emptyGroupSpecifier];
    [g3 setProperty:@"Bật/tắt nút" forKey:@"label"];
    [specs addObject:g3];
    for (NSArray *b in buttons) {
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
- (void)moveButton:(NSString *)key delta:(NSInteger)delta {
    NSMutableDictionary *prefs = md_readPrefs();
    NSArray *buttons = md_buttons();
    NSArray *sorted = [buttons sortedArrayUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
        NSInteger oa = md_orderOf(prefs, a), ob = md_orderOf(prefs, b);
        if (oa != ob) return oa < ob ? NSOrderedAscending : NSOrderedDescending;
        return [a[2] compare:b[2]];
    }];
    NSInteger idx = -1;
    for (NSInteger i = 0; i < (NSInteger)sorted.count; i++) {
        if ([sorted[i][0] isEqualToString:key]) { idx = i; break; }
    }
    NSInteger other = idx + delta;
    if (idx < 0 || other < 0 || other >= (NSInteger)sorted.count) return;
    NSMutableArray *reordered = [sorted mutableCopy];
    [reordered exchangeObjectAtIndex:idx withObjectAtIndex:other];
    for (NSInteger i = 0; i < (NSInteger)reordered.count; i++) {
        prefs[[@"order_" stringByAppendingString:reordered[i][0]]] = @(i + 1);
    }
    [prefs writeToFile:md_prefsPath atomically:YES];
    md_postReload();
    @try { [self setValue:nil forKey:@"_specifiers"]; } @catch (NSException *e) {}
    if ([self respondsToSelector:@selector(reloadSpecifiers)]) [self reloadSpecifiers];
}
- (void)moveUp_undo { [self moveButton:@"undo" delta:-1]; }
- (void)moveUp_copy { [self moveButton:@"copy" delta:-1]; }
- (void)moveUp_selectall { [self moveButton:@"selectall" delta:-1]; }
- (void)moveUp_paste { [self moveButton:@"paste" delta:-1]; }
- (void)moveUp_translate { [self moveButton:@"translate" delta:-1]; }
- (void)moveUp_quote { [self moveButton:@"quote" delta:-1]; }
- (void)moveUp_dismiss { [self moveButton:@"dismiss" delta:-1]; }
- (void)moveDown_undo { [self moveButton:@"undo" delta:1]; }
- (void)moveDown_copy { [self moveButton:@"copy" delta:1]; }
- (void)moveDown_selectall { [self moveButton:@"selectall" delta:1]; }
- (void)moveDown_paste { [self moveButton:@"paste" delta:1]; }
- (void)moveDown_translate { [self moveButton:@"translate" delta:1]; }
- (void)moveDown_quote { [self moveButton:@"quote" delta:1]; }
- (void)moveDown_dismiss { [self moveButton:@"dismiss" delta:1]; }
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
}
- (void)resetPrefs {
    [[NSFileManager defaultManager] removeItemAtPath:md_prefsPath error:nil];
    md_postReload();
    @try { [self setValue:nil forKey:@"_specifiers"]; } @catch (NSException *e) {}
    if ([self respondsToSelector:@selector(reloadSpecifiers)]) [self reloadSpecifiers];
}
@end
