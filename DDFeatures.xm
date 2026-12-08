#import <UIKit/UIKit.h>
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

// Same primary path as Android: render complete fields already in this row.
static void DDPresentCompleteRow(id chooser, UICollectionViewCell *cell, NSIndexPath *path) {
    if(!DDEnabled(@"plainSearch")) return;
    NSArray *items=DDValue(chooser,@"items");
    if(![items isKindOfClass:[NSArray class]] || path.item>=items.count) return;
    id item=items[path.item];
    NSString *mobile=DDString(DDValue(item,@"mobile"));
    NSString *name=DDString(DDValue(item,@"customerName"));
    if(!mobile.length) { mobile=DDString(DDValue(item,@"receiverMobile")); name=DDString(DDValue(item,@"receiverName")); }
    NSString *stateKey=(mobile.length>=7 && ![mobile containsString:@"*"])?@"directSearchRows":@"directSearchMissingRows";
    [DDPreferences() setInteger:[DDPreferences() integerForKey:stateKey]+1 forKey:stateKey];
    [DDPreferences() setObject:NSStringFromClass([item class]) forKey:@"directSearchModelClass"];
    if(mobile.length<7 || [mobile containsString:@"*"]) return;
    UILabel *label=DDValue(cell,@"titleLabel");
    UIButton *eye=DDValue(cell,@"eyeBtn");
    if(![label isKindOfClass:[UILabel class]]) return;
    NSString *text=mobile;
    if(name.length && ![name containsString:@"*"]) text=[mobile stringByAppendingFormat:@"  %@",name];
    NSMutableAttributedString *display=[[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName:label.font?:[UIFont preferredFontForTextStyle:UIFontTextStyleBody],NSForegroundColorAttributeName:label.textColor?:[UIColor labelColor]}];
    NSString *query=DDString(DDValue(chooser,@"searchContent"));
    if(query.length) {
        NSRange range=[mobile rangeOfString:query];
        if(range.location!=NSNotFound) [display addAttribute:NSForegroundColorAttributeName value:[UIColor systemRedColor] range:range];
    }
    label.attributedText=display;
    if([eye isKindOfClass:[UIButton class]]) eye.selected=YES;
}
%hook AMYZPackageSearchUserChooseView
- (UICollectionViewCell *)collectionView:(UICollectionView *)view cellForItemAtIndexPath:(NSIndexPath *)path {
    UICollectionViewCell *cell=%orig;
    DDPresentCompleteRow(self,cell,path);
    return cell;
}
%end
%hook AMXNSearchUserChooseView
- (UICollectionViewCell *)collectionView:(UICollectionView *)view cellForItemAtIndexPath:(NSIndexPath *)path {
    UICollectionViewCell *cell=%orig;
    DDPresentCompleteRow(self,cell,path);
    return cell;
}
%end
