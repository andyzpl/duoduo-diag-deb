#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <cmath>
#import "DDPreferences.h"
#import "DDMenu.h"
#import "DDStay.h"

static NSArray *DDSettingKeys(void) {
    return @[@"hideAds", @"plainSearch", @"sortSearch", @"sortByCode"];
}
static NSArray *DDSettingTitles(void) {
    return @[@"隐藏首页／搜索广告", @"搜索显示完整信息", @"搜索排序", @"按取件码排序（关闭按时间）", @"首页菜单", @"我的页面菜单", @"导出诊断", @"滞留标签颜色"];
}
@interface DDPreferenceSwitch : UISwitch
@property(nonatomic,copy) NSString *preferenceKey;
@end
@implementation DDPreferenceSwitch
- (instancetype)initWithFrame:(CGRect)frame {
    self=[super initWithFrame:frame];
    if(self) [self addTarget:self action:@selector(ddChanged:) forControlEvents:UIControlEventValueChanged];
    return self;
}
- (void)ddChanged:(UISwitch *)sender { DDSetEnabled(self.preferenceKey,sender.on); }
@end

static void DDShareDiagnostics(UIViewController *presenter, UIView *anchor) {
    UIActivityIndicatorView *spinner=[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.center=presenter.view.center;
    [presenter.view addSubview:spinner]; [spinner startAnimating];
    NSString *systemVersion=[UIDevice currentDevice].systemVersion;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"正在生成诊断报告");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSDictionary *info=[NSBundle mainBundle].infoDictionary;
        NSMutableDictionary *report=[@{@"pluginVersion":@"0.1.0-dev7", @"generatedAt":[[NSDate date] description],
            @"appVersion":info[@"CFBundleShortVersionString"]?:@"?", @"appBuild":info[@"CFBundleVersion"]?:@"?",
            @"bundle":info[@"CFBundleIdentifier"]?:@"?", @"systemVersion":systemVersion,
            @"note":@"Static hook candidates; device acceptance pending. No customer data, tokens or raw network responses included."} mutableCopy];
        NSMutableDictionary *settings=[NSMutableDictionary dictionary];
        for(NSString *key in DDSettingKeys()) settings[key]=@(DDEnabled(key));
        settings[@"stayBackgroundEnabled"]=@(DDEnabled(@"stayBackgroundEnabled"));
        report[@"settings"]=settings;
        report[@"stayLabels"]=@{@"renderObserved":@([DDPreferences() integerForKey:@"stayRenderObserved"]), @"matched":@([DDPreferences() integerForKey:@"stayMatched"]), @"applied":@([DDPreferences() integerForKey:@"stayApplied"])};
        report[@"directSearch"]=@{@"mode":@"native-formatter-per-model", @"completeCalls":@([DDPreferences() integerForKey:@"nativeSearchCompleteCalls"]), @"missingCalls":@([DDPreferences() integerForKey:@"nativeSearchMissingCalls"])};
        report[@"menuCatalogs"]=@{@"home":[DDPreferences() stringArrayForKey:@"homeCatalog"]?:@[], @"mine":[DDPreferences() stringArrayForKey:@"mineCatalog"]?:@[]};
        NSMutableDictionary *hooks=[NSMutableDictionary dictionary];
        NSDictionary *candidates=@{@"AMYZSettingViewController":@"setupDataSource", @"AMYZPackageSearchResponseModel":@"items",
            @"AMXNSearchPhoneItem":@"desensitizeMobile", @"AMYZPackageSearchViewController":@"topBannerEnable"};
        for(NSString *name in candidates) hooks[name]=@([NSClassFromString(name) instancesRespondToSelector:NSSelectorFromString(candidates[name])]);
        report[@"availableSelectors"]=hooks;
        NSError *error=nil;
        NSData *data=[NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:&error];
        NSURL *directory=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:[NSUUID UUID].UUIDString isDirectory:YES];
        [[NSFileManager defaultManager] createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:&error];
        NSURL *file=[directory URLByAppendingPathComponent:@"duoduo-diagnostics.json"];
        BOOL success=data && [data writeToURL:file options:NSDataWritingAtomic error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            [spinner removeFromSuperview];
            if(!success) {
                UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"导出失败" message:@"请检查设备剩余空间，再点击导出。" preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
                [presenter presentViewController:alert animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil]; return;
            }
            UIActivityViewController *share=[[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
            share.popoverPresentationController.sourceView=anchor?:presenter.view;
            share.popoverPresentationController.sourceRect=anchor?anchor.bounds:CGRectMake(CGRectGetMidX(presenter.view.bounds),CGRectGetMidY(presenter.view.bounds),1,1);
            share.completionWithItemsHandler=^(UIActivityType type, BOOL completed, NSArray *items, NSError *err){
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{ [[NSFileManager defaultManager] removeItemAtURL:directory error:nil]; });
            };
            [presenter presentViewController:share animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
        });
    });
}

@interface DDPluginSettingsController : UITableViewController
@end
@implementation DDPluginSettingsController
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"插件设置";
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=56;
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return DDSettingTitles().count; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.text=DDSettingTitles()[path.row];
    cell.textLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory=YES; cell.textLabel.numberOfLines=0;
    if(path.row<DDSettingKeys().count) {
        DDPreferenceSwitch *toggle=[[DDPreferenceSwitch alloc] initWithFrame:CGRectZero];
        toggle.preferenceKey=DDSettingKeys()[path.row]; toggle.on=DDEnabled(toggle.preferenceKey);
        toggle.accessibilityLabel=cell.textLabel.text; cell.accessoryView=toggle;
    } else cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:!UIAccessibilityIsReduceMotionEnabled()];
    if(path.row<DDSettingKeys().count) {
        NSString *key=DDSettingKeys()[path.row]; DDSetEnabled(key,!DDEnabled(key));
        [table reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
    } else if(path.row==4 || path.row==5) {
        DDMenuController *menu=[[DDMenuController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        menu.scope=path.row==4?@"home":@"mine";
        [self.navigationController pushViewController:menu animated:!UIAccessibilityIsReduceMotionEnabled()];
    } else if(path.row==6) DDShareDiagnostics(self,[table cellForRowAtIndexPath:path]);
    else if(path.row==7) {
        DDStaySettingsController *settings=[[DDStaySettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        [self.navigationController pushViewController:settings animated:!UIAccessibilityIsReduceMotionEnabled()];
    }
}
@end

// Append below the About row without shifting native index paths.
static char DDAboutCountKey, DDNativeAboutPathKey;
static NSIndexPath *DDAboutPath(id controller) {
    NSIndexPath *captured=objc_getAssociatedObject(controller,&DDNativeAboutPathKey);
    if(captured) return captured;
    @try {
        NSArray *sections=[controller valueForKey:@"sections"];
        for(NSUInteger section=0;section<sections.count;section++) {
            NSArray *items=sections[section];
            for(NSUInteger row=0;row<items.count;row++) {
                if([[items[row] valueForKey:@"itemType"] unsignedIntegerValue]==2) return [NSIndexPath indexPathForItem:row inSection:section];
            }
        }
    } @catch(NSException *e) {}
    return [NSIndexPath indexPathForItem:0 inSection:0];
}
static NSInteger DDAboutSection(id controller) { return DDAboutPath(controller).section; }
static BOOL DDIsPluginPath(id controller, NSIndexPath *path) {
    NSNumber *count=objc_getAssociatedObject(controller,&DDAboutCountKey);
    return count && path.section==DDAboutSection(controller) && path.item==count.integerValue;
}
%hook AMYZSettingViewController
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)view { return %orig; }
- (NSInteger)collectionView:(UICollectionView *)view numberOfItemsInSection:(NSInteger)section {
    NSInteger original=%orig;
    if(section!=DDAboutSection(self)) return original;
    objc_setAssociatedObject(self,&DDAboutCountKey,@(original),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return original+1;
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)view cellForItemAtIndexPath:(NSIndexPath *)path {
    if(!DDIsPluginPath(self,path)) {
        UICollectionViewCell *original=%orig;
        @try {
            UILabel *label=[original valueForKey:@"titleLabel"];
            if([label.text hasPrefix:@"关于"]) objc_setAssociatedObject(self,&DDNativeAboutPathKey,path,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } @catch(NSException *e) {}
        return original;
    }
    Class nativeCell=NSClassFromString(@"AMYZSettingItemCell");
    [view registerClass:nativeCell forCellWithReuseIdentifier:@"DDPluginSettingNative"];
    UICollectionViewCell *cell=[view dequeueReusableCellWithReuseIdentifier:@"DDPluginSettingNative" forIndexPath:path];
    NSIndexPath *about=DDAboutPath(self);
    NSArray *sections=[(id)self valueForKey:@"sections"];
    id templateModel=sections[about.section][about.item];
    NSUInteger itemType=[[templateModel valueForKey:@"itemType"] unsignedIntegerValue];
    id response=nil; // Verified About branch does not read responseModel.
    ((void (*)(id,SEL,NSUInteger,id))objc_msgSend)(cell,@selector(layoutWithItemType:responseModel:),itemType,response);
    UILabel *title=[cell valueForKey:@"titleLabel"];
    title.text=@"插件设置";
    UILabel *detail=[cell valueForKey:@"descLabel"];
    detail.text=@"";
    cell.accessibilityLabel=@"插件设置"; cell.accessibilityTraits=UIAccessibilityTraitButton;
    return cell;
}
- (CGSize)collectionView:(UICollectionView *)view layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)path {
    if(DDIsPluginPath(self,path)) return %orig(view,layout,DDAboutPath(self));
    return %orig;
}
- (UIEdgeInsets)collectionView:(UICollectionView *)view layout:(UICollectionViewLayout *)layout insetForSectionAtIndex:(NSInteger)section {
    return %orig;
}
- (void)collectionView:(UICollectionView *)view didSelectItemAtIndexPath:(NSIndexPath *)path {
    if(DDIsPluginPath(self,path)) {
        DDPluginSettingsController *settings=[[DDPluginSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        [[(UIViewController *)self navigationController] pushViewController:settings animated:!UIAccessibilityIsReduceMotionEnabled()];
        return;
    }
    %orig;
}
%end
