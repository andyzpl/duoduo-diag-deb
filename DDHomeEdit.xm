#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "DDPreferences.h"

static char DDHomeEditorKey;
static char DDHomeEditButtonKey;

static id DDHomeGet(id object, SEL selector) {
    if (![object respondsToSelector:selector]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

@interface DDHomeEditCell : UICollectionViewCell
@property(nonatomic,strong) UILabel *nameLabel;
@property(nonatomic,strong) UIButton *visibilityButton;
@end

@implementation DDHomeEditCell
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.contentView.backgroundColor = UIColor.secondarySystemBackgroundColor;
        self.nameLabel = [[UILabel alloc] init];
        self.nameLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        self.nameLabel.adjustsFontForContentSizeCategory = YES;
        self.nameLabel.textColor = UIColor.labelColor;
        self.nameLabel.numberOfLines = 0;
        self.nameLabel.isAccessibilityElement = NO;
        self.visibilityButton = [UIButton buttonWithType:UIButtonTypeSystem];
        self.visibilityButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        self.visibilityButton.titleLabel.adjustsFontForContentSizeCategory = YES;
        [self.visibilityButton setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[self.nameLabel, self.visibilityButton]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.spacing = 4;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12],
            [stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8],
            [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],
            [self.visibilityButton.heightAnchor constraintGreaterThanOrEqualToConstant:44]
        ]];
    }
    return self;
}
@end

@interface DDHomeEditor : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property(nonatomic,weak) UIViewController *host;
@property(nonatomic,strong) NSMutableArray<NSString *> *names;
@property(nonatomic,strong) NSMutableSet<NSString *> *hidden;
@property(nonatomic,strong) UICollectionView *grid;
@property(nonatomic,strong) UILabel *messageLabel;
@property(nonatomic) CGSize lastGridSize;
- (BOOL)moveName:(NSString *)name direction:(NSInteger)direction;
- (void)cancel;
@end

@implementation DDHomeEditor
- (instancetype)init {
    if ((self = [super init])) {
        NSArray *catalog = [DDPreferences() stringArrayForKey:@"homeCatalog"] ?: @[];
        self.names = [NSMutableArray array];
        for (NSString *name in [DDPreferences() stringArrayForKey:@"homeOrder"])
            if ([catalog containsObject:name] && ![self.names containsObject:name]) [self.names addObject:name];
        for (NSString *name in catalog)
            if (name.length && ![self.names containsObject:name]) [self.names addObject:name];
        self.hidden = [NSMutableSet setWithArray:[DDPreferences() stringArrayForKey:@"homeHidden"] ?: @[]];
        for (NSString *name in self.names)
            if ([name containsString:@"设置"]) [self.hidden removeObject:name];
    }
    return self;
}
- (UIButton *)headerButton:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [button.widthAnchor constraintGreaterThanOrEqualToConstant:60].active = YES;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return button;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UILabel *title = [[UILabel alloc] init];
    title.text = @"编辑菜单";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.labelColor;
    title.numberOfLines = 0;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self headerButton:@"取消" action:@selector(cancel)], title,
        [self headerButton:@"完成" action:@selector(done)]
    ]];
    header.spacing = 12;
    header.alignment = UIStackViewAlignmentCenter;
    self.messageLabel = [[UILabel alloc] init];
    self.messageLabel.text = self.names.count ? @"长按拖动排序，点按切换显隐；完成后生效。" : @"暂无菜单，请取消并等待首页加载后重试。";
    self.messageLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    self.messageLabel.adjustsFontForContentSizeCategory = YES;
    self.messageLabel.textColor = UIColor.labelColor;
    self.messageLabel.numberOfLines = 0;
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 8;
    layout.sectionInset = UIEdgeInsetsMake(8, 12, 12, 12);
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.grid.backgroundColor = UIColor.systemBackgroundColor;
    self.grid.dataSource = self;
    self.grid.delegate = self;
    self.grid.alwaysBounceVertical = YES;
    [self.grid registerClass:DDHomeEditCell.class forCellWithReuseIdentifier:@"DDHomeEditCell"];
    [self.grid addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
    for (UIView *view in @[header, self.messageLabel, self.grid]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:8],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12],
        [self.messageLabel.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:8],
        [self.messageLabel.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [self.messageLabel.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [self.grid.topAnchor constraintEqualToAnchor:self.messageLabel.bottomAnchor constant:8],
        [self.grid.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.grid.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.grid.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!CGSizeEqualToSize(self.lastGridSize, self.grid.bounds.size)) {
        self.lastGridSize = self.grid.bounds.size;
        [self.grid.collectionViewLayout invalidateLayout];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self.grid.collectionViewLayout invalidateLayout];
}
- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.names.count;
}
- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)path {
    CGFloat available = MAX(1, collectionView.bounds.size.width - 24);
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    NSInteger columns = large ? 1 : (available >= 360 ? 3 : (available >= 220 ? 2 : 1));
    CGFloat width = floor((available - (columns - 1) * 8) / columns);
    UIFont *font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    CGRect text = [self.names[path.item] boundingRectWithSize:CGSizeMake(MAX(1, width - 24), CGFLOAT_MAX)
        options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
        attributes:@{NSFontAttributeName:font} context:nil];
    CGFloat buttonHeight = MAX(44, [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline].lineHeight + 16);
    return CGSizeMake(width, MAX(104, ceil(text.size.height) + buttonHeight + 20));
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)path {
    DDHomeEditCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"DDHomeEditCell" forIndexPath:path];
    NSString *name = self.names[path.item];
    BOOL visible = ![self.hidden containsObject:name];
    BOOL pinned = [name containsString:@"设置"];
    cell.nameLabel.text = name;
    [cell.visibilityButton setTitle:visible ? @"✓ 显示" : @"○ 已隐藏" forState:UIControlStateNormal];
    cell.visibilityButton.accessibilityLabel = name;
    cell.visibilityButton.accessibilityValue = visible ? @"显示" : @"已隐藏";
    cell.visibilityButton.accessibilityHint = pinned ? @"设置入口始终保留；可用操作调整顺序" : @"点按切换显隐；可用操作调整顺序";
    cell.visibilityButton.accessibilityTraits = UIAccessibilityTraitButton | (visible ? UIAccessibilityTraitSelected : 0);
    [cell.visibilityButton removeTarget:nil action:NULL forControlEvents:UIControlEventTouchUpInside];
    [cell.visibilityButton addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventTouchUpInside];
    __weak DDHomeEditor *weakSelf = self;
    cell.visibilityButton.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"上移" actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
            return [weakSelf moveName:name direction:-1];
        }],
        [[UIAccessibilityCustomAction alloc] initWithName:@"下移" actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
            return [weakSelf moveName:name direction:1];
        }]
    ];
    return cell;
}
- (void)toggle:(UIButton *)sender {
    CGPoint point = [sender convertPoint:CGPointMake(CGRectGetMidX(sender.bounds), CGRectGetMidY(sender.bounds)) toView:self.grid];
    NSIndexPath *path = [self.grid indexPathForItemAtPoint:point];
    if (!path || path.item >= self.names.count) return;
    NSString *name = self.names[path.item];
    if ([name containsString:@"设置"]) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"设置入口始终显示");
        return;
    }
    if ([self.hidden containsObject:name]) [self.hidden removeObject:name];
    else [self.hidden addObject:name];
    [UIView performWithoutAnimation:^{ [self.grid reloadItemsAtIndexPaths:@[path]]; }];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,
        ((DDHomeEditCell *)[self.grid cellForItemAtIndexPath:path]).visibilityButton);
}
- (BOOL)collectionView:(UICollectionView *)collectionView canMoveItemAtIndexPath:(NSIndexPath *)path { return YES; }
- (void)collectionView:(UICollectionView *)collectionView moveItemAtIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    if (source.item >= self.names.count || destination.item >= self.names.count) return;
    NSString *name = self.names[source.item];
    [self.names removeObjectAtIndex:source.item];
    [self.names insertObject:name atIndex:destination.item];
}
- (BOOL)moveName:(NSString *)name direction:(NSInteger)direction {
    NSUInteger index = [self.names indexOfObject:name];
    if (index == NSNotFound) return NO;
    NSInteger target = (NSInteger)index + direction;
    if (target < 0 || target >= (NSInteger)self.names.count) return NO;
    [self.grid cancelInteractiveMovement];
    [self collectionView:self.grid moveItemAtIndexPath:[NSIndexPath indexPathForItem:index inSection:0]
        toIndexPath:[NSIndexPath indexPathForItem:target inSection:0]];
    [UIView performWithoutAnimation:^{ [self.grid reloadData]; }];
    NSIndexPath *path = [NSIndexPath indexPathForItem:target inSection:0];
    [self.grid scrollToItemAtIndexPath:path atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:!UIAccessibilityIsReduceMotionEnabled()];
    [self.grid layoutIfNeeded];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,
        ((DDHomeEditCell *)[self.grid cellForItemAtIndexPath:path]).visibilityButton);
    return YES;
}
- (void)drag:(UILongPressGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self.grid];
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan: {
            NSIndexPath *path = [self.grid indexPathForItemAtPoint:point];
            if (path) [self.grid beginInteractiveMovementForItemAtIndexPath:path];
            break;
        }
        case UIGestureRecognizerStateChanged: [self.grid updateInteractiveMovementTargetPosition:point]; break;
        case UIGestureRecognizerStateEnded: [self.grid endInteractiveMovement]; break;
        default: [self.grid cancelInteractiveMovement]; break;
    }
}
- (void)cancel {
    [self.grid cancelInteractiveMovement];
    UIViewController *host = self.host;
    [self willMoveToParentViewController:nil];
    [self.view removeFromSuperview];
    [self removeFromParentViewController];
    if (objc_getAssociatedObject(host, &DDHomeEditorKey) == self)
        objc_setAssociatedObject(host, &DDHomeEditorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
}
- (void)done {
    [self.grid endInteractiveMovement];
    UIViewController *host = self.host;
    id viewModel = DDHomeGet(host, @selector(viewModel));
    id response = DDHomeGet(viewModel, @selector(homeRespModel));
    SEL refresh = @selector(refreshDataWithHomeModel:);
    id collection = DDHomeGet(host, @selector(collectionView));
    if (!response || ![viewModel respondsToSelector:refresh] || ![collection isKindOfClass:UICollectionView.class]) {
        self.messageLabel.text = @"首页尚未就绪，请稍后点完成，或取消后重试。";
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, self.messageLabel.text);
        return;
    }
    [DDPreferences() setObject:[self.names copy] forKey:@"homeOrder"];
    [DDPreferences() setObject:self.hidden.allObjects forKey:@"homeHidden"];
    ((void (*)(id, SEL, id))objc_msgSend)(viewModel, refresh, response);
    [(UICollectionView *)collection reloadData];
    [self cancel];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"首页菜单已保存");
}
@end

static void DDHomeInstallEditButton(UIViewController *host) {
    UIBarButtonItem *button = objc_getAssociatedObject(host, &DDHomeEditButtonKey);
    if (!button) {
        button = [[UIBarButtonItem alloc] initWithTitle:@"编辑菜单" style:UIBarButtonItemStylePlain
            target:host action:@selector(dd_homeEditMenus)];
        button.accessibilityLabel = @"编辑首页菜单";
        objc_setAssociatedObject(host, &DDHomeEditButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSArray *original = host.navigationItem.rightBarButtonItems ?: @[];
    if (![original containsObject:button]) {
        NSMutableArray *items = [original mutableCopy];
        [items addObject:button];
        host.navigationItem.rightBarButtonItems = items;
    }
}

%hook AMYZHomeViewController
- (void)viewDidLoad {
    %orig;
    DDHomeInstallEditButton((UIViewController *)self);
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    DDHomeInstallEditButton((UIViewController *)self);
}
- (void)viewWillDisappear:(BOOL)animated {
    [(DDHomeEditor *)objc_getAssociatedObject(self, &DDHomeEditorKey) cancel];
    %orig;
}
%new
- (void)dd_homeEditMenus {
    UIViewController *host = (UIViewController *)self;
    if (objc_getAssociatedObject(host, &DDHomeEditorKey)) return;
    DDHomeEditor *editor = [[DDHomeEditor alloc] init];
    editor.host = host;
    objc_setAssociatedObject(host, &DDHomeEditorKey, editor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [host addChildViewController:editor];
    editor.view.translatesAutoresizingMaskIntoConstraints = NO;
    [host.view addSubview:editor.view];
    UILayoutGuide *safe = host.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [editor.view.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [editor.view.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [editor.view.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [editor.view.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor]
    ]];
    [editor didMoveToParentViewController:host];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, editor.messageLabel);
}
%end
