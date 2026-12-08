#import "DDStay.h"
#import "DDPreferences.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <limits.h>

static NSString *const DDStayEnabledKey = @"stayBackgroundEnabled";
static NSString *const DDStayYellowUpperKey = @"stayYellowUpper";
static NSString *const DDStayOrangeUpperKey = @"stayOrangeUpper";
// Native "Retention Signal" theme: system Dynamic Type; only tag colors are custom.
// Semantic tokens: yellow surface/ink and orange surface/ink, light and dark.
static const unsigned DDStayYellowSurfaceLight = 0xFFF4CC, DDStayYellowInkLight = 0x594300;
static const unsigned DDStayOrangeSurfaceLight = 0xFFE4CC, DDStayOrangeInkLight = 0x693400;
static const unsigned DDStayYellowSurfaceDark = 0x4A3D12, DDStayYellowInkDark = 0xFFF0B3;
static const unsigned DDStayOrangeSurfaceDark = 0x51321B, DDStayOrangeInkDark = 0xFFE0BD;

static void DDStayBounds(NSInteger *a, NSInteger *b) {
    NSUserDefaults *p = DDPreferences();
    NSInteger first = [p objectForKey:DDStayYellowUpperKey] ? [p integerForKey:DDStayYellowUpperKey] : 3;
    NSInteger second = [p objectForKey:DDStayOrangeUpperKey] ? [p integerForKey:DDStayOrangeUpperKey] : 6;
    if(first < 1 || second <= first || second >= NSIntegerMax) { first = 3; second = 6; }
    *a = first; *b = second;
}
static id DDStayGet(id object, NSString *key) {
    @try { return [object valueForKey:key]; } @catch(NSException *e) { return nil; }
}
static NSInteger DDStayParseText(NSString *text) {
    if(![text isKindOfClass:NSString.class] || ![text hasPrefix:@"滞留"] || ![text hasSuffix:@"天"] || text.length < 4) return 0;
    NSString *digits = [text substringWithRange:NSMakeRange(2, text.length - 3)];
    unsigned long long value = 0;
    for(NSUInteger i = 0; i < digits.length; i++) {
        unichar c = [digits characterAtIndex:i];
        if(c < '0' || c > '9' || value > ((unsigned long long)NSIntegerMax - (c - '0')) / 10) return 0;
        value = value * 10 + c - '0';
    }
    return (NSInteger)value;
}
@interface DDStayOwner : NSObject
@property(nonatomic,weak) id package;
@end
@implementation DDStayOwner
@end
static char DDStayOwnerKey, DDStayOriginalKey, DDStayDiagnosticKey;
static void DDStayCount(id model, NSUInteger bit, NSString *key) {
    if(!model) return;
    @synchronized(model) {
        NSUInteger flags = [objc_getAssociatedObject(model, &DDStayDiagnosticKey) unsignedIntegerValue];
        if(flags & bit) return;
        objc_setAssociatedObject(model, &DDStayDiagnosticKey, @(flags | bit), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        NSUserDefaults *p = DDPreferences();
        NSInteger n = [p integerForKey:key];
        if(n < NSIntegerMax) [p setInteger:n+1 forKey:key];
    });
}
static NSHashTable *DDStayViews;
static NSInteger DDStayDays(id model) {
    DDStayOwner *owner = objc_getAssociatedObject(model, &DDStayOwnerKey);
    id package = owner.package;
    if(package && [package respondsToSelector:@selector(stayDays)]) {
        // stayTag association identifies the semantic tag even when its text is templated.
        id current = ((id (*)(id,SEL))objc_msgSend)(package, @selector(stayTag));
        if(current == model) {
            NSInteger days = ((NSInteger (*)(id,SEL))objc_msgSend)(package, @selector(stayDays));
            return days > 0 ? days : 0;
        }
        return 0; // A previously associated tag has been replaced: do not recolor it.
    }
    NSString *text = DDStayGet(model, @"text");
    NSInteger parsed = DDStayParseText(text);
    if(!parsed) {
        NSString *value = DDStayGet(model, @"value");
        if([text isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) parsed = DDStayParseText([text stringByAppendingString:value]);
    }
    return parsed;
}
static id DDStayRenderModel(id model, UITraitCollection *traits) {
    DDStayCount(model, 1, @"stayRenderObserved");
    NSInteger days = DDStayDays(model);
    if(days > 0) DDStayCount(model, 2, @"stayMatched");
    if(!DDEnabled(DDStayEnabledKey)) return model;
    NSInteger a, b; DDStayBounds(&a, &b);
    if(days < 1 || days > b) return model; // Official styling, including red, stays authoritative.
    BOOL yellow = days <= a, dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    unsigned surface = yellow ? (dark ? DDStayYellowSurfaceDark : DDStayYellowSurfaceLight) : (dark ? DDStayOrangeSurfaceDark : DDStayOrangeSurfaceLight);
    unsigned ink = yellow ? (dark ? DDStayYellowInkDark : DDStayYellowInkLight) : (dark ? DDStayOrangeInkDark : DDStayOrangeInkLight);
    // Proven metadata getters/setters only; never change the server-owned instance.
    id copy = [[[model class] alloc] init];
    if(!copy) return model;
    @try {
        for(NSString *key in @[@"startColor", @"text", @"endColor", @"value", @"textColor", @"borderColor", @"borderWidth", @"bgColor", @"scope", @"tagPosi"]) {
            [copy setValue:[model valueForKey:key] forKey:key];
        }
        // NBTagView consumes am_argbColorWithHexString:; carry explicit opaque alpha.
        NSString *bg = [NSString stringWithFormat:@"#FF%06X", surface];
        [copy setValue:bg forKey:@"bgColor"];
        [copy setValue:bg forKey:@"startColor"];
        [copy setValue:bg forKey:@"endColor"];
        [copy setValue:bg forKey:@"borderColor"];
        [copy setValue:[NSString stringWithFormat:@"#FF%06X", ink] forKey:@"textColor"];
    } @catch(NSException *e) { return model; }
    DDStayCount(model, 4, @"stayApplied");
    return copy;
}
static void DDStayRefreshViews(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        for(UIView *view in DDStayViews.allObjects) {
            id original = objc_getAssociatedObject(view, &DDStayOriginalKey);
            if(original) ((void (*)(id,SEL,id))objc_msgSend)(view, @selector(layoutWithTagItemModel:), original);
        }
    });
}
%hook AMYZPackageModel
- (id)stayTag {
    id tag = %orig;
    if(tag) {
        DDStayOwner *owner = [DDStayOwner new]; owner.package = self;
        objc_setAssociatedObject(tag, &DDStayOwnerKey, owner, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return tag;
}
%end
%hook AMYZTagView
- (void)layoutWithTagItemModel:(id)model {
    objc_setAssociatedObject(self, &DDStayOriginalKey, model, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [DDStayViews addObject:self];
    id rendered = DDStayRenderModel(model, [(UIView *)self traitCollection]);
    %orig(rendered);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    UIView *view = (UIView *)self;
    if(previous.userInterfaceStyle != view.traitCollection.userInterfaceStyle) {
        id original = objc_getAssociatedObject(self, &DDStayOriginalKey);
        if(original) ((void (*)(id,SEL,id))objc_msgSend)(self, @selector(layoutWithTagItemModel:), original);
    }
}
%end

@interface DDStaySettingsController ()
@property(nonatomic,strong) UITextField *yellowField;
@property(nonatomic,strong) UITextField *orangeField;
@property(nonatomic,copy) NSString *validationMessage;
@end
@implementation DDStaySettingsController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"滞留标签背景";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"保存上限" style:UIBarButtonItemStyleDone target:self action:@selector(saveBounds)];
    NSInteger a,b; DDStayBounds(&a,&b);
    self.yellowField = [self fieldWithValue:a label:@"浅黄色上限（天）"];
    self.orangeField = [self fieldWithValue:b label:@"浅橙色上限（天）"];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
}
- (UITextField *)fieldWithValue:(NSInteger)value label:(NSString *)label {
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0,0,120,44)];
    field.text = [NSString stringWithFormat:@"%ld",(long)value];
    field.keyboardType = UIKeyboardTypeNumberPad;
    field.textAlignment = NSTextAlignmentRight;
    field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    field.adjustsFontForContentSizeCategory = YES;
    field.textColor = UIColor.labelColor;
    field.accessibilityLabel = label;
    field.accessibilityHint = @"输入正整数，再点保存上限";
    return field;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 1 : 3; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return section == 0 ? @"标签背景" : @"天数上限"; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if(section == 0) return @"默认关闭。仅处理“滞留N天”标签；0天、缺失天数和其他标签保持原样。";
    NSInteger a,b; DDStayBounds(&a,&b);
    return self.validationMessage ?: [NSString stringWithFormat:@"当前：1–%ld天浅黄色；%ld–%ld天浅橙色；≥%ld天保留官方样式（原有红色保持原样）。默认上限为3天、6天。修改后点“保存上限”。",(long)a,(long)(a+1),(long)b,(long)(b+1)];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.textLabel.numberOfLines = 0;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if(path.section == 0) {
        cell.textLabel.text = @"启用滞留标签背景";
        UISwitch *control = [UISwitch new]; control.on = DDEnabled(DDStayEnabledKey);
        control.accessibilityLabel = cell.textLabel.text;
        [control addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = control;
    } else if(path.row < 2) {
        cell.textLabel.text = path.row == 0 ? @"浅黄色上限（天）" : @"浅橙色上限（天）";
        cell.accessoryView = path.row == 0 ? self.yellowField : self.orangeField;
    } else {
        cell.textLabel.text = @"恢复默认上限（3天、6天）";
        cell.textLabel.textColor = UIColor.labelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessibilityTraits |= UIAccessibilityTraitButton;
    }
    return cell;
}
- (void)toggle:(UISwitch *)control { DDSetEnabled(DDStayEnabledKey,control.on); }
- (BOOL)readUpper:(UITextField *)field value:(NSInteger *)outValue {
    NSString *digits = field.text;
    if(!digits.length) return NO;
    unsigned long long value = 0;
    for(NSUInteger i=0; i<digits.length; i++) {
        unichar c=[digits characterAtIndex:i];
        if(c<'0' || c>'9' || value>((unsigned long long)NSIntegerMax-1-(c-'0'))/10) return NO;
        value=value*10+c-'0';
    }
    *outValue=(NSInteger)value; return value>0;
}
- (void)saveBounds {
    NSInteger a=0,b=0;
    BOOL validA=[self readUpper:self.yellowField value:&a];
    BOOL validB=[self readUpper:self.orangeField value:&b];
    if(!validA || !validB || b<=a) {
        self.validationMessage=@"请输入正整数，并让浅橙色上限大于浅黄色上限（例如3和6）；修改后再次保存。";
        [self.tableView reloadData];
        [(!validA ? self.yellowField : self.orangeField) becomeFirstResponder];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,self.validationMessage);
        return;
    }
    [DDPreferences() setInteger:a forKey:DDStayYellowUpperKey];
    [DDPreferences() setInteger:b forKey:DDStayOrangeUpperKey];
    self.validationMessage=nil;
    [self.view endEditing:YES];
    [self.tableView reloadData];
    [[NSNotificationCenter defaultCenter] postNotificationName:DDPreferencesChanged object:nil];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"滞留天数上限已保存");
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:!UIAccessibilityIsReduceMotionEnabled()];
    if(path.section==1 && path.row==2) {
        self.yellowField.text=@"3"; self.orangeField.text=@"6";
        [self saveBounds];
    }
}
@end
%ctor {
    DDStayViews = [NSHashTable weakObjectsHashTable];
    %init;
    [[NSNotificationCenter defaultCenter] addObserverForName:DDPreferencesChanged object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { DDStayRefreshViews(); }];
}
