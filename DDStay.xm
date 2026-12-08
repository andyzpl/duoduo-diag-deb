#import "DDStay.h"
#import "DDPreferences.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <limits.h>

static NSString *const DDStayEnabledKey = @"stayBackgroundEnabled";
static NSString *const DDStayYellowUpperKey = @"stayYellowUpper";
static NSString *const DDStayOrangeUpperKey = @"stayOrangeUpper";
// Retention Signal: semantic surface/ink tokens; native system typography remains unchanged.
static NSString *const DDStayFirstPaletteKey = @"stayFirstPalette";
static NSString *const DDStaySecondPaletteKey = @"staySecondPalette";
static NSArray *DDStayPaletteIDs(void) { return @[@"blue", @"green", @"yellow", @"orange", @"purple", @"original"]; }
static NSArray *DDStayPaletteNames(void) { return @[@"浅蓝色", @"浅绿色", @"浅黄色", @"浅橙色", @"浅紫色", @"官方原样"]; }
// Each row: light surface, light ink, dark surface, dark ink.
static const unsigned DDStayPaletteTokens[][4] = {
    {0xDCEEFF, 0x163E66, 0x183B56, 0xD5ECFF}, // blue
    {0xDDF3E4, 0x205537, 0x1D4230, 0xD7F5E1}, // green
    {0xFFF4CC, 0x594300, 0x4A3D12, 0xFFF0B3}, // yellow
    {0xFFE4CC, 0x693400, 0x51321B, 0xFFE0BD}, // orange
    {0xEEE3FF, 0x50306F, 0x3D2C50, 0xF0DFFF}  // purple
};
static NSString *DDStayPaletteID(NSInteger band) {
    NSString *value = [DDPreferences() stringForKey:band == 0 ? DDStayFirstPaletteKey : DDStaySecondPaletteKey];
    return [DDStayPaletteIDs() containsObject:value ?: @""] ? value : (band == 0 ? @"blue" : @"orange");
}
static NSUInteger DDStayPaletteIndex(NSInteger band) { return [DDStayPaletteIDs() indexOfObject:DDStayPaletteID(band)]; }
static UIColor *DDStayUIColor(unsigned rgb) {
    return [UIColor colorWithRed:((rgb >> 16)&255)/255.0 green:((rgb >> 8)&255)/255.0 blue:(rgb&255)/255.0 alpha:1];
}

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
    NSUInteger palette = DDStayPaletteIndex(days <= a ? 0 : 1);
    if(palette >= 5) return model;
    BOOL dark = traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    unsigned surface = DDStayPaletteTokens[palette][dark ? 2 : 0];
    unsigned ink = DDStayPaletteTokens[palette][dark ? 3 : 1];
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
        // Preserve original gradient existence and border/geometry semantics.
        for(NSString *key in @[@"startColor", @"endColor"]) {
            id channel = [model valueForKey:key];
            if([channel isKindOfClass:NSString.class] && [channel length] > 0) [copy setValue:bg forKey:key];
        }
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

@interface DDStayPaletteController : UITableViewController
@property(nonatomic) NSInteger band;
@end
@implementation DDStayPaletteController
- (instancetype)initWithBand:(NSInteger)band {
    self=[super initWithStyle:UITableViewStyleInsetGrouped];
    if(self) { self.band=band; self.title=band==0 ? @"第一档配色" : @"第二档配色"; }
    return self;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return DDStayPaletteIDs().count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.text=DDStayPaletteNames()[path.row];
    cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory=YES;
    cell.textLabel.numberOfLines=0;
    BOOL selected=path.row==(NSInteger)DDStayPaletteIndex(self.band);
    cell.accessoryType=selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.accessibilityTraits |= UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    if(path.row<5) {
        BOOL dark=self.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark;
        unsigned surface=DDStayPaletteTokens[path.row][dark ? 2 : 0], ink=DDStayPaletteTokens[path.row][dark ? 3 : 1];
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(44,44), NO, 0);
        [DDStayUIColor(surface) setFill]; UIRectFill(CGRectMake(0,0,44,44));
        [@"天" drawAtPoint:CGPointMake(13,11) withAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:17],NSForegroundColorAttributeName:DDStayUIColor(ink)}];
        cell.imageView.image=UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext();
        cell.imageView.isAccessibilityElement=NO;
    }
    return cell;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.rowHeight=UITableViewAutomaticDimension; self.tableView.estimatedRowHeight=60; }
- (void)traitCollectionDidChange:(UITraitCollection *)previous { [super traitCollectionDidChange:previous]; [self.tableView reloadData]; }
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [DDPreferences() setObject:DDStayPaletteIDs()[path.row] forKey:self.band==0 ? DDStayFirstPaletteKey : DDStaySecondPaletteKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:DDPreferencesChanged object:nil];
    [tableView reloadData];
    [tableView deselectRowAtIndexPath:path animated:!UIAccessibilityIsReduceMotionEnabled()];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,[NSString stringWithFormat:@"已选择%@",DDStayPaletteNames()[path.row]]);
}
@end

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
    self.yellowField = [self fieldWithValue:a label:@"第一档上限（天）"];
    self.orangeField = [self fieldWithValue:b label:@"第二档上限（天）"];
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
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 1 : (section == 1 ? 3 : 2); }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return section == 0 ? @"标签背景" : (section == 1 ? @"天数上限" : @"每档配色"); }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if(section == 0) return @"默认关闭。仅处理“滞留N天”标签；0天、缺失天数和其他标签保持原样。";
    if(section == 2) return @"第一档默认浅蓝色，第二档默认浅橙色。选择官方原样可单独保留该档官方样式；超过第二档上限始终保留官方样式。配色不调整标签字号或尺寸。";
    NSInteger a,b; DDStayBounds(&a,&b);
    return self.validationMessage ?: [NSString stringWithFormat:@"当前：第一档1–%ld天；第二档%ld–%ld天；≥%ld天保留官方样式（原有红色保持原样）。默认上限为3天、6天。修改后点“保存上限”。",(long)a,(long)(a+1),(long)b,(long)(b+1)];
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
    } else if(path.section == 2) {
        cell.textLabel.text=[NSString stringWithFormat:@"%@：%@",path.row==0 ? @"第一档" : @"第二档",DDStayPaletteNames()[DDStayPaletteIndex(path.row)]];
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
        cell.accessibilityTraits |= UIAccessibilityTraitButton;
    } else if(path.row < 2) {
        cell.textLabel.text = path.row == 0 ? @"第一档上限（天）" : @"第二档上限（天）";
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
        self.validationMessage=@"请输入正整数，并让第二档上限大于第一档上限（例如3和6）；修改后再次保存。";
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
    if(path.section==2) {
        [self.navigationController pushViewController:[[DDStayPaletteController alloc] initWithBand:path.row] animated:!UIAccessibilityIsReduceMotionEnabled()];
    } else if(path.section==1 && path.row==2) {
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
