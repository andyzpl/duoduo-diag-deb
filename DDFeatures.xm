#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "DDPreferences.h"
#import "DDMenu.h"
#include "DDSortCore.h"

static id DDValue(id object, NSString *key) {
    @try { return [object valueForKey:key]; } @catch(NSException *exception) { return nil; }
}
static NSString *DDString(id value) { return [value isKindOfClass:[NSString class]]?value:@""; }
static NSArray *DDSorted(NSArray *items) {
    if(!DDEnabled(@"sortSearch") || ![items isKindOfClass:[NSArray class]] || items.count<2) return items;
    std::vector<dd::SortRow> rows;
    for(id item in items) {
        id flag=DDValue(item,@"canOut");
        NSString *desc=DDString(DDValue(item,@"waybillStatusDesc"));
        BOOL pending=([flag respondsToSelector:@selector(boolValue)] && [flag boolValue]) || [desc containsString:@"待自提"] || [desc containsString:@"待出库"];
        NSString *code=DDString(DDValue(item,@"pickupCode"));
        rows.push_back({(bool)pending,std::string(code.UTF8String?:"")});
    }
    auto indices=dd::sortedIndices(rows,DDEnabled(@"sortByCode"));
    NSMutableArray *result=[NSMutableArray arrayWithCapacity:items.count];
    for(size_t index:indices) [result addObject:items[index]];
    return result;
}
%hook AMYZPackageSearchResponseModel
- (NSArray *)items { return DDSorted(%orig); }
%end

// Only prefer complete fields already present in the current response.
// No extra lookup, inferred digits, or fabricated customer data.
%hook AMXNSearchPhoneItem
- (NSString *)desensitizeMobile {
    NSString *plain=DDString(DDValue(self,@"receiverMobile"));
    if(DDEnabled(@"plainSearch") && plain.length && ![plain containsString:@"*"]) return plain;
    return %orig;
}
- (NSString *)desensitizeName {
    NSString *plain=DDString(DDValue(self,@"receiverName"));
    if(DDEnabled(@"plainSearch") && plain.length && ![plain containsString:@"*"]) return plain;
    return %orig;
}
%end

%hook AMYZPackageSearchViewController
- (BOOL)topBannerEnable {
    if(DDEnabled(@"hideAds")) return NO;
    return %orig;
}
%end

%hook AMYZHomeResponseModel
- (NSArray *)menuList { return DDFilterMenus(%orig,@"home"); }
- (NSArray *)bannerList { if(DDEnabled(@"hideAds")) return @[]; return %orig; }
%end

%hook AMYZPersonalViewModel
- (void)updateContentWithResponseModel:(id)model {
    %orig;
    NSArray *sections=DDValue(self,@"sections");
    for(id section in sections) {
        NSArray *items=DDValue(section,@"itemModels");
        NSArray *filtered=DDFilterMenus(items,@"mine");
        if([filtered isKindOfClass:[NSArray class]]) {
            @try { [section setValue:[filtered mutableCopy] forKey:@"itemModels"]; } @catch(NSException *e) {}
        }
    }
}
%end

// Use the app's bound button action, never fabricate request IDs or callback types.
static char DDRevealAttemptsKey;
static CFTimeInterval DDNextRevealTime=0;
static void DDAutoRevealChooser(id chooser, UICollectionView *view, UICollectionViewCell *cell, NSIndexPath *path) {
    if(!DDEnabled(@"plainSearch")) return;
    UILabel *title=DDValue(cell,@"titleLabel");
    UIButton *eye=DDValue(cell,@"eyeBtn");
    if(![title isKindOfClass:[UILabel class]] || ![eye isKindOfClass:[UIButton class]] || ![title.text containsString:@"*"]) return;
    NSArray *items=DDValue(chooser,@"items");
    if(![items isKindOfClass:[NSArray class]] || path.item>=items.count) return;
    id item=items[path.item];
    NSHashTable *attempts=objc_getAssociatedObject(chooser,&DDRevealAttemptsKey);
    if(!attempts) { attempts=[NSHashTable weakObjectsHashTable]; objc_setAssociatedObject(chooser,&DDRevealAttemptsKey,attempts,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    if([attempts containsObject:item]) return;
    __weak UICollectionViewCell *weakCell=cell;
    __weak UICollectionView *weakView=view;
    __weak id weakChooser=chooser;
    // Official handlers use a shared approximately one-second reentry guard.
    CFTimeInterval nowTime=[NSDate timeIntervalSinceReferenceDate];
    CFTimeInterval scheduled=MAX(nowTime,DDNextRevealTime);
    DDNextRevealTime=scheduled+1.5;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((scheduled-nowTime)*NSEC_PER_SEC)),dispatch_get_main_queue(), ^{
        UICollectionViewCell *current=weakCell;
        UICollectionView *collection=weakView;
        id owner=weakChooser;
        if(!owner || !current.window || !DDEnabled(@"plainSearch") || ![[collection indexPathForCell:current] isEqual:path]) return;
        NSArray *now=DDValue(owner,@"items");
        if(path.item>=now.count || now[path.item]!=item || [attempts containsObject:item]) return;
        UIButton *button=DDValue(current,@"eyeBtn");
        UILabel *label=DDValue(current,@"titleLabel");
        if(![button isKindOfClass:[UIButton class]] || !button.enabled || button.hidden || button.selected || ![label.text containsString:@"*"]) return;
        BOOL bound=NO;
        for(id target in button.allTargets) {
            if(target==owner && [[button actionsForTarget:target forControlEvent:UIControlEventTouchUpInside] containsObject:@"eyeBtnClick:"]) { bound=YES; break; }
        }
        if(!bound || button.tag!=(NSInteger)path.item) return;
        [attempts addObject:item];
        [button sendAction:NSSelectorFromString(@"eyeBtnClick:") to:owner forEvent:nil];
    });
}
%hook AMYZPackageSearchUserChooseView
- (UICollectionViewCell *)collectionView:(UICollectionView *)view cellForItemAtIndexPath:(NSIndexPath *)path {
    UICollectionViewCell *cell=%orig;
    DDAutoRevealChooser(self,view,cell,path);
    return cell;
}
%end
%hook AMXNSearchUserChooseView
- (UICollectionViewCell *)collectionView:(UICollectionView *)view cellForItemAtIndexPath:(NSIndexPath *)path {
    UICollectionViewCell *cell=%orig;
    DDAutoRevealChooser(self,view,cell,path);
    return cell;
}
%end
