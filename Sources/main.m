#import <Cocoa/Cocoa.h>

static NSString * const kBundleId           = @"com.agylimitbar.app";
static NSString * const kPrefBarMode        = @"barDisplayMode";      // 0 = G + C, 1 = 5h / Wk, 2 = Min
static NSString * const kPrefRefreshMin     = @"refreshMinutes";      // 2, 5, 10, 15
static NSString * const kPrefCachedItems    = @"cachedUsageItems";
static NSString * const kPrefLastUpdated    = @"lastUpdatedEpoch";
static NSString * const kPrefSourceLabel    = @"sourceLabel";
static NSString * const kPrefSSHHost        = @"sshHost";             // Optional: e.g. "my-server"
static NSString * const kPrefRemoteAgyPath  = @"remoteAgyPath";       // Default: "~/.local/bin/agy"
static NSString * const kPrefAccountLabel   = @"accountLabel";        // Optional subtitle
static NSString * const kPrefPanelURL       = @"panelURL";            // Optional dashboard URL

// -----------------------------------------------------------------------------
// MARK: - Localization (Automatic Turkish / English based on macOS language)
// -----------------------------------------------------------------------------

static BOOL AGYIsTurkishLocale(void) {
    static BOOL isTR = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *lang = [NSLocale preferredLanguages].firstObject.lowercaseString;
        isTR = [lang hasPrefix:@"tr"];
    });
    return isTR;
}

static NSString *AGYL(NSString *en, NSString *tr) {
    return AGYIsTurkishLocale() ? tr : en;
}

// -----------------------------------------------------------------------------
// MARK: - Model
// -----------------------------------------------------------------------------

@interface AGYQuotaItem : NSObject
@property (nonatomic, copy) NSString *groupName;
@property (nonatomic, copy) NSString *windowName;
@property (nonatomic, assign) NSInteger percent;
@property (nonatomic, copy) NSString *resetISO;
- (NSDictionary *)toDictionary;
+ (instancetype)fromDictionary:(NSDictionary *)dict;
@end

@implementation AGYQuotaItem
- (NSDictionary *)toDictionary {
    return @{
        @"group": self.groupName ?: @"",
        @"window": self.windowName ?: @"",
        @"percent": @(self.percent),
        @"resetISO": self.resetISO ?: @""
    };
}
+ (instancetype)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    AGYQuotaItem *item = [AGYQuotaItem new];
    item.groupName = [dict[@"group"] isKindOfClass:[NSString class]] ? dict[@"group"] : @"";
    item.windowName = [dict[@"window"] isKindOfClass:[NSString class]] ? dict[@"window"] : @"";
    item.percent = [dict[@"percent"] integerValue];
    item.resetISO = [dict[@"resetISO"] isKindOfClass:[NSString class]] ? dict[@"resetISO"] : @"";
    return item;
}
@end

// -----------------------------------------------------------------------------
// MARK: - Helpers
// -----------------------------------------------------------------------------

static NSColor *AGYColorForPercent(NSInteger pct) {
    if (pct >= 50) return [NSColor systemGreenColor];
    if (pct >= 20) return [NSColor systemOrangeColor];
    return [NSColor systemRedColor];
}

static NSDate *AGYParseISODate(NSString *iso) {
    if (iso.length == 0) return nil;
    static NSISO8601DateFormatter *fmtFrac = nil;
    static NSISO8601DateFormatter *fmtPlain = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fmtFrac = [NSISO8601DateFormatter new];
        fmtFrac.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        fmtPlain = [NSISO8601DateFormatter new];
        fmtPlain.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    });
    NSDate *d = [fmtFrac dateFromString:iso];
    if (!d) d = [fmtPlain dateFromString:iso];
    return d;
}

static NSString *AGYFormatResetTime(NSString *iso, NSInteger percent) {
    if (iso.length == 0) {
        return percent >= 100
            ? AGYL(@"Full · No active reset timer", @"Tam dolu · Aktif sayaç yok")
            : AGYL(@"No reset time reported", @"Sıfırlanma bilgisi yok");
    }
    NSDate *target = AGYParseISODate(iso);
    if (!target) return iso;

    NSTimeInterval diff = [target timeIntervalSinceNow];
    if (diff <= 60) {
        return AGYL(@"Resets: Soon", @"Sıfırlanma: Az sonra");
    }

    NSInteger totalMins = (NSInteger)llround(diff / 60.0);
    NSInteger days = totalMins / (60 * 24);
    NSInteger hours = (totalMins % (60 * 24)) / 60;
    NSInteger mins = totalMins % 60;

    NSString *rel = nil;
    if (AGYIsTurkishLocale()) {
        if (days > 0) {
            rel = hours > 0
                ? [NSString stringWithFormat:@"%ld gün %ld sa", (long)days, (long)hours]
                : [NSString stringWithFormat:@"%ld gün", (long)days];
        } else if (hours > 0) {
            rel = mins > 0
                ? [NSString stringWithFormat:@"%ld sa %ld dk", (long)hours, (long)mins]
                : [NSString stringWithFormat:@"%ld sa", (long)hours];
        } else {
            rel = [NSString stringWithFormat:@"%ld dk", (long)mins];
        }
    } else {
        if (days > 0) {
            rel = hours > 0
                ? [NSString stringWithFormat:@"%ldd %ldh", (long)days, (long)hours]
                : [NSString stringWithFormat:@"%ldd", (long)days];
        } else if (hours > 0) {
            rel = mins > 0
                ? [NSString stringWithFormat:@"%ldh %ldm", (long)hours, (long)mins]
                : [NSString stringWithFormat:@"%ldh", (long)hours];
        } else {
            rel = [NSString stringWithFormat:@"%ldm", (long)mins];
        }
    }

    static NSDateFormatter *clockFmt = nil;
    static NSDateFormatter *dayClockFmt = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSLocale *loc = [NSLocale currentLocale];
        clockFmt = [NSDateFormatter new];
        clockFmt.locale = loc;
        clockFmt.dateFormat = @"HH:mm";
        dayClockFmt = [NSDateFormatter new];
        dayClockFmt.locale = loc;
        dayClockFmt.dateFormat = @"d MMM HH:mm";
    });

    NSString *absStr = (days > 0) ? [dayClockFmt stringFromDate:target] : [clockFmt stringFromDate:target];
    return [NSString stringWithFormat:@"%@: %@ (%@)", AGYL(@"Resets", @"Sıfırlanma"), rel, absStr];
}

static NSString *AGYStripANSI(NSString *input) {
    if (!input.length) return @"";
    NSError *err = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\x1B\\[[0-9;]*[A-Za-z]" options:0 error:&err];
    if (!re) return input;
    return [re stringByReplacingMatchesInString:input options:0 range:NSMakeRange(0, input.length) withTemplate:@""];
}

static NSArray<AGYQuotaItem *> *AGYParseUsageOutput(NSString *rawOutput) {
    NSString *clean = AGYStripANSI(rawOutput);
    NSArray<NSString *> *lines = [clean componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray<AGYQuotaItem *> *items = [NSMutableArray array];

    for (NSString *rawLine in lines) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length == 0) continue;

        NSArray<NSString *> *cols = [line componentsSeparatedByString:@"\t"];
        if (cols.count < 3) {
            NSError *err = nil;
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"\\s{2,}" options:0 error:&err];
            if (re) {
                NSString *joined = [re stringByReplacingMatchesInString:line options:0 range:NSMakeRange(0, line.length) withTemplate:@"\t"];
                cols = [joined componentsSeparatedByString:@"\t"];
            }
        }
        if (cols.count < 3) continue;

        NSString *group = [cols[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *window = [cols[1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *pctStr = [[cols[2] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] stringByReplacingOccurrencesOfString:@"%" withString:@""];
        NSString *resetISO = (cols.count >= 4)
            ? [cols[3] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
            : @"";

        NSScanner *scanner = [NSScanner scannerWithString:pctStr];
        NSInteger pctVal = 0;
        if (![scanner scanInteger:&pctVal]) continue;
        if (pctVal < 0) pctVal = 0;
        if (pctVal > 100) pctVal = 100;

        AGYQuotaItem *item = [AGYQuotaItem new];
        item.groupName = group;
        item.windowName = window;
        item.percent = pctVal;
        item.resetISO = resetISO;
        [items addObject:item];
    }
    return items;
}

static BOOL AGYMatchesRegex(NSString *str, NSString *pattern) {
    if (!str.length) return NO;
    NSError *err = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:&err];
    if (!re) return NO;
    NSRange full = NSMakeRange(0, str.length);
    return [re rangeOfFirstMatchInString:str options:0 range:full].location != NSNotFound;
}

static BOOL AGYIsValidSSHHost(NSString *host) {
    // Disallow leading '-' (SSH option injection) and any whitespace/metacharacters
    return AGYMatchesRegex(host, @"^[A-Za-z0-9][A-Za-z0-9._@:-]{0,127}$");
}

static BOOL AGYIsValidRemotePath(NSString *path) {
    // Allow optional "~/" prefix followed strictly by safe POSIX path chars
    return AGYMatchesRegex(path, @"^(~/)?[A-Za-z0-9._/-]{1,200}$");
}

static BOOL AGYIsValidHTTPURL(NSString *urlStr) {
    if (!urlStr.length) return NO;
    NSURL *u = [NSURL URLWithString:urlStr];
    if (!u || !u.host.length) return NO;
    NSString *scheme = u.scheme.lowercaseString;
    return [scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"];
}

static NSString *AGYLaunchAgentPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/LaunchAgents/com.agylimitbar.app.plist"];
}

static BOOL AGYIsLaunchAtLoginEnabled(void) {
    return [[NSFileManager defaultManager] fileExistsAtPath:AGYLaunchAgentPath()];
}

static void AGYSetLaunchAtLogin(BOOL enabled) {
    NSString *plistPath = AGYLaunchAgentPath();
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!enabled) {
        [fm removeItemAtPath:plistPath error:nil];
        return;
    }
    NSString *dir = [plistPath stringByDeletingLastPathComponent];
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];

    NSString *execPath = [[NSBundle mainBundle] executablePath];
    if (!execPath.length) {
        execPath = @"/Applications/AGY Limit Bar.app/Contents/MacOS/AGYLimitBar";
    }
    NSDictionary *plist = @{
        @"Label": kBundleId,
        @"ProgramArguments": @[execPath],
        @"RunAtLoad": @YES,
        @"KeepAlive": @NO
    };
    [plist writeToFile:plistPath atomically:YES];
}

// -----------------------------------------------------------------------------
// MARK: - Custom Views
// -----------------------------------------------------------------------------

@interface AGYFlippedView : NSView
@end
@implementation AGYFlippedView
- (BOOL)isFlipped { return YES; }
@end

@interface AGYCardView : AGYFlippedView
@end
@implementation AGYCardView
- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5) xRadius:10 yRadius:10];
    [[[NSColor labelColor] colorWithAlphaComponent:0.045] setFill];
    [path fill];
    [[[NSColor separatorColor] colorWithAlphaComponent:0.55] setStroke];
    path.lineWidth = 1.0;
    [path stroke];
}
@end

@interface AGYBannerView : AGYFlippedView
@end
@implementation AGYBannerView
- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5) xRadius:8 yRadius:8];
    [[[NSColor systemOrangeColor] colorWithAlphaComponent:0.14] setFill];
    [path fill];
    [[[NSColor systemOrangeColor] colorWithAlphaComponent:0.45] setStroke];
    path.lineWidth = 1.0;
    [path stroke];
}
@end

@interface AGYProgressBarView : NSView
@property (nonatomic, assign) double fraction;
@property (nonatomic, strong) NSColor *barColor;
@end

@implementation AGYProgressBarView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _fraction = 0.0;
        _barColor = [NSColor systemGreenColor];
    }
    return self;
}
- (void)setFraction:(double)fraction {
    _fraction = MAX(0.0, MIN(1.0, fraction));
    [self setNeedsDisplay:YES];
}
- (void)setBarColor:(NSColor *)barColor {
    _barColor = barColor ?: [NSColor systemGreenColor];
    [self setNeedsDisplay:YES];
}
- (void)drawRect:(NSRect)dirtyRect {
    NSRect b = self.bounds;
    CGFloat radius = b.size.height / 2.0;

    NSBezierPath *track = [NSBezierPath bezierPathWithRoundedRect:b xRadius:radius yRadius:radius];
    [[[NSColor labelColor] colorWithAlphaComponent:0.10] setFill];
    [track fill];

    if (self.fraction > 0.005) {
        CGFloat fillW = MAX(b.size.height, b.size.width * self.fraction);
        if (fillW > b.size.width) fillW = b.size.width;
        NSRect fillRect = NSMakeRect(0, 0, fillW, b.size.height);
        NSBezierPath *fillPath = [NSBezierPath bezierPathWithRoundedRect:fillRect xRadius:radius yRadius:radius];
        [self.barColor setFill];
        [fillPath fill];
    }
}
@end

@interface AGYQuotaRowView : AGYFlippedView
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *percentLabel;
@property (nonatomic, strong) AGYProgressBarView *progressBar;
@property (nonatomic, strong) NSTextField *resetLabel;
- (instancetype)initWithFrame:(NSRect)frame title:(NSString *)title;
- (void)updateWithItem:(AGYQuotaItem *)item;
@end

@implementation AGYQuotaRowView
- (instancetype)initWithFrame:(NSRect)frame title:(NSString *)title {
    self = [super initWithFrame:frame];
    if (self) {
        CGFloat w = frame.size.width;

        _titleLabel = [NSTextField labelWithString:title];
        _titleLabel.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _titleLabel.textColor = [NSColor labelColor];
        _titleLabel.frame = NSMakeRect(0, 0, w - 58, 16);
        [self addSubview:_titleLabel];

        _percentLabel = [NSTextField labelWithString:@"—"];
        _percentLabel.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightBold];
        _percentLabel.alignment = NSTextAlignmentRight;
        _percentLabel.textColor = [NSColor secondaryLabelColor];
        _percentLabel.frame = NSMakeRect(w - 56, -1, 56, 17);
        [self addSubview:_percentLabel];

        _progressBar = [[AGYProgressBarView alloc] initWithFrame:NSMakeRect(0, 21, w, 7)];
        [self addSubview:_progressBar];

        _resetLabel = [NSTextField labelWithString:AGYL(@"Waiting for data...", @"Veri bekleniyor...")];
        _resetLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular];
        _resetLabel.textColor = [NSColor secondaryLabelColor];
        _resetLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _resetLabel.frame = NSMakeRect(0, 32, w, 14);
        [self addSubview:_resetLabel];
    }
    return self;
}

- (void)updateWithItem:(AGYQuotaItem *)item {
    if (!item) {
        self.percentLabel.stringValue = @"—";
        self.percentLabel.textColor = [NSColor secondaryLabelColor];
        self.progressBar.fraction = 0.0;
        self.progressBar.barColor = [NSColor tertiaryLabelColor];
        self.resetLabel.stringValue = AGYL(@"No data yet", @"Veri henüz alınmadı");
        return;
    }
    NSColor *c = AGYColorForPercent(item.percent);
    self.percentLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)item.percent];
    self.percentLabel.textColor = c;
    self.progressBar.fraction = item.percent / 100.0;
    self.progressBar.barColor = c;
    self.resetLabel.stringValue = AGYFormatResetTime(item.resetISO, item.percent);
}
@end

// -----------------------------------------------------------------------------
// MARK: - Popover View Controller
// -----------------------------------------------------------------------------

@class AGYAppDelegate;

@interface AGYPopoverViewController : NSViewController
@property (nonatomic, weak) AGYAppDelegate *appDelegate;

@property (nonatomic, strong) NSTextField *subtitleLabel;
@property (nonatomic, strong) NSButton *refreshButton;
@property (nonatomic, strong) NSProgressIndicator *spinner;

@property (nonatomic, strong) AGYBannerView *errorBanner;
@property (nonatomic, strong) NSTextField *errorLabel;

@property (nonatomic, strong) AGYCardView *geminiCard;
@property (nonatomic, strong) NSTextField *geminiBadge;
@property (nonatomic, strong) AGYQuotaRowView *gemini5hRow;
@property (nonatomic, strong) AGYQuotaRowView *geminiWeeklyRow;

@property (nonatomic, strong) AGYCardView *claudeCard;
@property (nonatomic, strong) NSTextField *claudeBadge;
@property (nonatomic, strong) AGYQuotaRowView *claude5hRow;
@property (nonatomic, strong) AGYQuotaRowView *claudeWeeklyRow;

@property (nonatomic, strong) NSView *controlsContainer;
@property (nonatomic, strong) NSSegmentedControl *barModeControl;
@property (nonatomic, strong) NSPopUpButton *intervalPopup;
@property (nonatomic, strong) NSButton *launchCheckbox;

@property (nonatomic, strong) NSView *footerContainer;
@property (nonatomic, strong) NSTextField *lastUpdatedLabel;
@property (nonatomic, strong) NSButton *panelButton;

- (void)refreshUIWithItems:(NSArray<AGYQuotaItem *> *)items
               lastUpdated:(NSDate *)lastUpdated
                 isLoading:(BOOL)isLoading
               sourceLabel:(NSString *)sourceLabel
              accountLabel:(NSString *)accountLabel
                  panelURL:(NSString *)panelURL
                  errorMsg:(NSString *)errorMsg
                   barMode:(NSInteger)barMode
                refreshMin:(NSInteger)refreshMin;
@end

// -----------------------------------------------------------------------------
// MARK: - App Delegate Declaration
// -----------------------------------------------------------------------------

@interface AGYAppDelegate : NSObject <NSApplicationDelegate, NSPopoverDelegate>
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) AGYPopoverViewController *popoverVC;

@property (nonatomic, strong) dispatch_queue_t fetchQueue;
@property (nonatomic, assign) BOOL isFetching;
@property (nonatomic, strong) NSTimer *refreshTimer;
@property (nonatomic, strong) NSTimer *uiTickTimer;

@property (nonatomic, strong) NSArray<AGYQuotaItem *> *items;
@property (nonatomic, strong) NSDate *lastUpdated;
@property (nonatomic, copy) NSString *sourceLabel;
@property (nonatomic, copy) NSString *lastError;
@property (nonatomic, assign) NSInteger barMode;
@property (nonatomic, assign) NSInteger refreshMinutes;

@property (nonatomic, copy) NSString *sshHost;
@property (nonatomic, copy) NSString *remoteAgyPath;
@property (nonatomic, copy) NSString *accountLabel;
@property (nonatomic, copy) NSString *panelURL;

- (void)fetchNow;
- (void)didSelectBarMode:(NSInteger)mode;
- (void)didSelectRefreshMinutes:(NSInteger)minutes;
- (void)didToggleLaunchAtLogin:(BOOL)enabled;
- (void)openSettingsDialog;
- (void)openPanel;
- (void)quitApp;
@end

// -----------------------------------------------------------------------------
// MARK: - Popover View Controller Implementation
// -----------------------------------------------------------------------------

@implementation AGYPopoverViewController

static NSTextField *AGYMakeBadge(NSRect frame) {
    NSTextField *badge = [NSTextField labelWithString:@"—"];
    badge.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightSemibold];
    badge.alignment = NSTextAlignmentRight;
    badge.textColor = [NSColor secondaryLabelColor];
    badge.frame = frame;
    return badge;
}

- (void)loadView {
    CGFloat width = 352.0;
    CGFloat pad = 16.0;
    CGFloat innerW = width - pad * 2.0;

    AGYFlippedView *root = [[AGYFlippedView alloc] initWithFrame:NSMakeRect(0, 0, width, 472)];
    self.view = root;

    // --- Header ---
    NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSMakeRect(pad, 15, 22, 22)];
    if (@available(macOS 11.0, *)) {
        NSImage *img = [NSImage imageWithSystemSymbolName:@"sparkles" accessibilityDescription:@"AGY Limit Bar"];
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:16 weight:NSFontWeightSemibold];
        iconView.image = [img imageWithSymbolConfiguration:cfg];
        iconView.contentTintColor = [NSColor controlAccentColor];
    }
    [root addSubview:iconView];

    NSTextField *titleLabel = [NSTextField labelWithString:AGYL(@"Antigravity Limits", @"Antigravity Limitleri")];
    titleLabel.font = [NSFont systemFontOfSize:14 weight:NSFontWeightBold];
    titleLabel.textColor = [NSColor labelColor];
    titleLabel.frame = NSMakeRect(pad + 28, 12, innerW - 116, 18);
    [root addSubview:titleLabel];

    self.subtitleLabel = [NSTextField labelWithString:AGYL(@"Local agy CLI", @"Yerel agy CLI")];
    self.subtitleLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular];
    self.subtitleLabel.textColor = [NSColor secondaryLabelColor];
    self.subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.subtitleLabel.frame = NSMakeRect(pad + 28, 30, innerW - 116, 14);
    [root addSubview:self.subtitleLabel];

    self.spinner = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(width - pad - 114, 19, 14, 14)];
    self.spinner.style = NSProgressIndicatorStyleSpinning;
    self.spinner.controlSize = NSControlSizeSmall;
    self.spinner.displayedWhenStopped = NO;
    [root addSubview:self.spinner];

    NSButton *settingsBtn = [NSButton buttonWithTitle:@"⚙" target:self action:@selector(onSettingsClick:)];
    settingsBtn.bezelStyle = NSBezelStyleRounded;
    settingsBtn.controlSize = NSControlSizeSmall;
    settingsBtn.toolTip = AGYL(@"Connection & Display Settings", @"Bağlantı ve Görünüm Ayarları");
    settingsBtn.frame = NSMakeRect(width - pad - 96, 14, 28, 24);
    [root addSubview:settingsBtn];

    self.refreshButton = [NSButton buttonWithTitle:AGYL(@"Refresh", @"Yenile") target:self action:@selector(onRefreshClick:)];
    self.refreshButton.bezelStyle = NSBezelStyleRounded;
    self.refreshButton.controlSize = NSControlSizeSmall;
    self.refreshButton.frame = NSMakeRect(width - pad - 64, 14, 64, 24);
    [root addSubview:self.refreshButton];

    // --- Error Banner ---
    self.errorBanner = [[AGYBannerView alloc] initWithFrame:NSMakeRect(pad, 52, innerW, 44)];
    self.errorBanner.hidden = YES;
    self.errorLabel = [NSTextField wrappingLabelWithString:@""];
    self.errorLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    self.errorLabel.textColor = [NSColor systemOrangeColor];
    self.errorLabel.frame = NSMakeRect(10, 6, innerW - 20, 32);
    [self.errorBanner addSubview:self.errorLabel];
    [root addSubview:self.errorBanner];

    // --- Card 1: Gemini ---
    self.geminiCard = [self buildGroupCardWithTitle:AGYL(@"Gemini Models", @"Gemini Modelleri")
                                         symbolName:@"cpu"
                                              width:innerW
                                           outBadge:&_geminiBadge
                                           out5hRow:&_gemini5hRow
                                       outWeeklyRow:&_geminiWeeklyRow];
    [root addSubview:self.geminiCard];

    // --- Card 2: Claude & GPT ---
    self.claudeCard = [self buildGroupCardWithTitle:AGYL(@"Claude & GPT Models", @"Claude & GPT Modelleri")
                                         symbolName:@"bolt.horizontal.circle"
                                              width:innerW
                                           outBadge:&_claudeBadge
                                           out5hRow:&_claude5hRow
                                       outWeeklyRow:&_claudeWeeklyRow];
    [root addSubview:self.claudeCard];

    // --- Controls ---
    self.controlsContainer = [[AGYFlippedView alloc] initWithFrame:NSMakeRect(pad, 0, innerW, 92)];

    NSTextField *barLabel = [NSTextField labelWithString:AGYL(@"Menu Bar", @"Üst Bar")];
    barLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    barLabel.textColor = [NSColor secondaryLabelColor];
    barLabel.frame = NSMakeRect(0, 4, 74, 18);
    [self.controlsContainer addSubview:barLabel];

    self.barModeControl = [NSSegmentedControl segmentedControlWithLabels:@[@"G + C", AGYL(@"5h / Wk", @"5s / Hft"), @"Min"]
                                                            trackingMode:NSSegmentSwitchTrackingSelectOne
                                                                  target:self
                                                                  action:@selector(onBarModeChange:)];
    self.barModeControl.controlSize = NSControlSizeSmall;
    self.barModeControl.segmentStyle = NSSegmentStyleRounded;
    self.barModeControl.frame = NSMakeRect(78, 1, innerW - 78, 22);
    [self.controlsContainer addSubview:self.barModeControl];

    NSTextField *intLabel = [NSTextField labelWithString:AGYL(@"Refresh", @"Yenileme")];
    intLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
    intLabel.textColor = [NSColor secondaryLabelColor];
    intLabel.frame = NSMakeRect(0, 35, 74, 18);
    [self.controlsContainer addSubview:intLabel];

    self.intervalPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(78, 31, innerW - 78, 24) pullsDown:NO];
    self.intervalPopup.controlSize = NSControlSizeSmall;
    self.intervalPopup.font = [NSFont systemFontOfSize:11.5];
    [self.intervalPopup addItemsWithTitles:@[
        AGYL(@"Every 2 minutes",  @"Her 2 dakikada"),
        AGYL(@"Every 5 minutes",  @"Her 5 dakikada"),
        AGYL(@"Every 10 minutes", @"Her 10 dakikada"),
        AGYL(@"Every 15 minutes", @"Her 15 dakikada")
    ]];
    self.intervalPopup.target = self;
    self.intervalPopup.action = @selector(onIntervalChange:);
    [self.controlsContainer addSubview:self.intervalPopup];

    self.launchCheckbox = [NSButton checkboxWithTitle:AGYL(@"Launch automatically at login", @"Mac açılışında otomatik başlat")
                                               target:self
                                               action:@selector(onLaunchToggle:)];
    self.launchCheckbox.controlSize = NSControlSizeSmall;
    self.launchCheckbox.font = [NSFont systemFontOfSize:11.5];
    self.launchCheckbox.frame = NSMakeRect(0, 64, innerW, 20);
    self.launchCheckbox.state = AGYIsLaunchAtLoginEnabled() ? NSControlStateValueOn : NSControlStateValueOff;
    [self.controlsContainer addSubview:self.launchCheckbox];

    [root addSubview:self.controlsContainer];

    // --- Footer ---
    self.footerContainer = [[AGYFlippedView alloc] initWithFrame:NSMakeRect(pad, 0, innerW, 38)];
    NSBox *sep = [[NSBox alloc] initWithFrame:NSMakeRect(0, 0, innerW, 1)];
    sep.boxType = NSBoxSeparator;
    [self.footerContainer addSubview:sep];

    self.lastUpdatedLabel = [NSTextField labelWithString:AGYL(@"Updating...", @"Güncelleniyor...")];
    self.lastUpdatedLabel.font = [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightRegular];
    self.lastUpdatedLabel.textColor = [NSColor secondaryLabelColor];
    self.lastUpdatedLabel.frame = NSMakeRect(0, 12, 165, 16);
    [self.footerContainer addSubview:self.lastUpdatedLabel];

    self.panelButton = [NSButton buttonWithTitle:AGYL(@"Panel ↗", @"Panel ↗") target:self action:@selector(onPanelClick:)];
    self.panelButton.bezelStyle = NSBezelStyleRounded;
    self.panelButton.controlSize = NSControlSizeSmall;
    self.panelButton.frame = NSMakeRect(innerW - 128, 8, 66, 22);
    [self.footerContainer addSubview:self.panelButton];

    NSButton *quitBtn = [NSButton buttonWithTitle:AGYL(@"Quit", @"Çıkış") target:self action:@selector(onQuitClick:)];
    quitBtn.bezelStyle = NSBezelStyleRounded;
    quitBtn.controlSize = NSControlSizeSmall;
    quitBtn.frame = NSMakeRect(innerW - 56, 8, 56, 22);
    [self.footerContainer addSubview:quitBtn];

    [root addSubview:self.footerContainer];

    [self layoutVerticalWithErrorVisible:NO];
}

- (AGYCardView *)buildGroupCardWithTitle:(NSString *)title
                              symbolName:(NSString *)symbolName
                                   width:(CGFloat)width
                                outBadge:(NSTextField * __strong *)outBadge
                               out5hRow:(AGYQuotaRowView * __strong *)out5hRow
                           outWeeklyRow:(AGYQuotaRowView * __strong *)outWeeklyRow {
    CGFloat cardH = 136.0;
    CGFloat innerPad = 12.0;
    CGFloat rowW = width - innerPad * 2.0;

    AGYCardView *card = [[AGYCardView alloc] initWithFrame:NSMakeRect(16, 0, width, cardH)];

    NSImageView *sym = [[NSImageView alloc] initWithFrame:NSMakeRect(innerPad, 10, 15, 15)];
    if (@available(macOS 11.0, *)) {
        NSImage *img = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:title];
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:12 weight:NSFontWeightMedium];
        sym.image = [img imageWithSymbolConfiguration:cfg];
        sym.contentTintColor = [NSColor secondaryLabelColor];
    }
    [card addSubview:sym];

    NSTextField *hdr = [NSTextField labelWithString:title];
    hdr.font = [NSFont systemFontOfSize:12.5 weight:NSFontWeightSemibold];
    hdr.textColor = [NSColor labelColor];
    hdr.frame = NSMakeRect(innerPad + 20, 9, rowW - 84, 17);
    [card addSubview:hdr];

    NSTextField *badge = AGYMakeBadge(NSMakeRect(width - innerPad - 64, 10, 64, 15));
    [card addSubview:badge];
    if (outBadge) *outBadge = badge;

    AGYQuotaRowView *row5h = [[AGYQuotaRowView alloc] initWithFrame:NSMakeRect(innerPad, 34, rowW, 46)
                                                              title:AGYL(@"5-Hour Limit", @"5 Saatlik Limit")];
    [card addSubview:row5h];
    if (out5hRow) *out5hRow = row5h;

    AGYQuotaRowView *rowWeekly = [[AGYQuotaRowView alloc] initWithFrame:NSMakeRect(innerPad, 84, rowW, 46)
                                                                  title:AGYL(@"Weekly Limit", @"Haftalık Limit")];
    [card addSubview:rowWeekly];
    if (outWeeklyRow) *outWeeklyRow = rowWeekly;

    return card;
}

- (void)layoutVerticalWithErrorVisible:(BOOL)showError {
    CGFloat width = 352.0;
    CGFloat pad = 16.0;
    CGFloat y = 52.0;

    if (showError) {
        self.errorBanner.hidden = NO;
        self.errorBanner.frame = NSMakeRect(pad, y, width - pad * 2.0, 44);
        y += 52.0;
    } else {
        self.errorBanner.hidden = YES;
    }

    self.geminiCard.frame = NSMakeRect(pad, y, width - pad * 2.0, 136);
    y += 146.0;

    self.claudeCard.frame = NSMakeRect(pad, y, width - pad * 2.0, 136);
    y += 148.0;

    self.controlsContainer.frame = NSMakeRect(pad, y, width - pad * 2.0, 90);
    y += 96.0;

    self.footerContainer.frame = NSMakeRect(pad, y, width - pad * 2.0, 38);
    y += 44.0;

    NSRect f = self.view.frame;
    f.size.height = y;
    self.view.frame = f;
    self.preferredContentSize = NSMakeSize(width, y);
}

static AGYQuotaItem *AGYFindItem(NSArray<AGYQuotaItem *> *items, NSString *groupSub, NSString *windowSub) {
    NSString *gLow = groupSub.lowercaseString;
    NSString *wLow = windowSub.lowercaseString;
    for (AGYQuotaItem *it in items) {
        if ([it.groupName.lowercaseString containsString:gLow] &&
            [it.windowName.lowercaseString containsString:wLow]) {
            return it;
        }
    }
    return nil;
}

- (void)refreshUIWithItems:(NSArray<AGYQuotaItem *> *)items
               lastUpdated:(NSDate *)lastUpdated
                 isLoading:(BOOL)isLoading
               sourceLabel:(NSString *)sourceLabel
              accountLabel:(NSString *)accountLabel
                  panelURL:(NSString *)panelURL
                  errorMsg:(NSString *)errorMsg
                   barMode:(NSInteger)barMode
                refreshMin:(NSInteger)refreshMin {
    if (!self.isViewLoaded) return;

    NSString *src = sourceLabel.length ? sourceLabel : AGYL(@"Local CLI", @"Yerel CLI");
    if (accountLabel.length > 0) {
        self.subtitleLabel.stringValue = [NSString stringWithFormat:@"%@ · %@", accountLabel, src];
    } else {
        self.subtitleLabel.stringValue = [NSString stringWithFormat:@"%@: %@", AGYL(@"Source", @"Kaynak"), src];
    }

    self.panelButton.hidden = (panelURL.length == 0);

    if (isLoading) {
        [self.spinner startAnimation:nil];
        self.refreshButton.enabled = NO;
    } else {
        [self.spinner stopAnimation:nil];
        self.refreshButton.enabled = YES;
    }

    BOOL hasErr = (errorMsg.length > 0);
    if (hasErr) {
        self.errorLabel.stringValue = [NSString stringWithFormat:@"⚠ %@", errorMsg];
    }
    [self layoutVerticalWithErrorVisible:hasErr];

    AGYQuotaItem *g5 = AGYFindItem(items, @"gemini", @"five hour");
    AGYQuotaItem *gw = AGYFindItem(items, @"gemini", @"weekly");
    AGYQuotaItem *c5 = AGYFindItem(items, @"claude", @"five hour");
    AGYQuotaItem *cw = AGYFindItem(items, @"claude", @"weekly");

    [self.gemini5hRow updateWithItem:g5];
    [self.geminiWeeklyRow updateWithItem:gw];
    [self.claude5hRow updateWithItem:c5];
    [self.claudeWeeklyRow updateWithItem:cw];

    if (g5 && gw) {
        NSInteger gMin = MIN(g5.percent, gw.percent);
        self.geminiBadge.stringValue = gMin >= 50 ? AGYL(@"Healthy", @"Rahat")
                                     : (gMin >= 20 ? AGYL(@"Low", @"Dikkat") : AGYL(@"Critical", @"Kritik"));
        self.geminiBadge.textColor = AGYColorForPercent(gMin);
    } else {
        self.geminiBadge.stringValue = @"—";
        self.geminiBadge.textColor = [NSColor secondaryLabelColor];
    }

    if (c5 && cw) {
        NSInteger cMin = MIN(c5.percent, cw.percent);
        self.claudeBadge.stringValue = cMin >= 50 ? AGYL(@"Healthy", @"Rahat")
                                     : (cMin >= 20 ? AGYL(@"Low", @"Dikkat") : AGYL(@"Critical", @"Kritik"));
        self.claudeBadge.textColor = AGYColorForPercent(cMin);
    } else {
        self.claudeBadge.stringValue = @"—";
        self.claudeBadge.textColor = [NSColor secondaryLabelColor];
    }

    self.barModeControl.selectedSegment = MAX(0, MIN(2, barMode));

    NSInteger idx = 1;
    if (refreshMin <= 2) idx = 0;
    else if (refreshMin <= 5) idx = 1;
    else if (refreshMin <= 10) idx = 2;
    else idx = 3;
    [self.intervalPopup selectItemAtIndex:idx];

    self.launchCheckbox.state = AGYIsLaunchAtLoginEnabled() ? NSControlStateValueOn : NSControlStateValueOff;

    if (lastUpdated) {
        static NSDateFormatter *tf = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            tf = [NSDateFormatter new];
            tf.dateFormat = @"HH:mm:ss";
        });
        self.lastUpdatedLabel.stringValue = [NSString stringWithFormat:@"%@: %@", AGYL(@"Updated", @"Son"), [tf stringFromDate:lastUpdated]];
    } else {
        self.lastUpdatedLabel.stringValue = isLoading
            ? AGYL(@"Updating...", @"Güncelleniyor...")
            : AGYL(@"Waiting for data", @"Veri bekleniyor");
    }
}

- (void)onRefreshClick:(id)sender { [self.appDelegate fetchNow]; }
- (void)onSettingsClick:(id)sender { [self.appDelegate openSettingsDialog]; }
- (void)onBarModeChange:(NSSegmentedControl *)sender { [self.appDelegate didSelectBarMode:sender.selectedSegment]; }
- (void)onIntervalChange:(NSPopUpButton *)sender {
    NSArray<NSNumber *> *mins = @[@2, @5, @10, @15];
    NSInteger idx = MAX(0, MIN((NSInteger)mins.count - 1, sender.indexOfSelectedItem));
    [self.appDelegate didSelectRefreshMinutes:mins[idx].integerValue];
}
- (void)onLaunchToggle:(NSButton *)sender { [self.appDelegate didToggleLaunchAtLogin:(sender.state == NSControlStateValueOn)]; }
- (void)onPanelClick:(id)sender { [self.appDelegate openPanel]; }
- (void)onQuitClick:(id)sender { [self.appDelegate quitApp]; }

@end

// -----------------------------------------------------------------------------
// MARK: - App Delegate Implementation
// -----------------------------------------------------------------------------

@implementation AGYAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    self.fetchQueue = dispatch_queue_create("com.agylimitbar.app.fetch", DISPATCH_QUEUE_SERIAL);
    [self loadPersistedState];

    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    NSStatusBarButton *btn = self.statusItem.button;
    btn.target = self;
    btn.action = @selector(onStatusBarClick:);
    [btn sendActionOn:(NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp)];

    self.popoverVC = [AGYPopoverViewController new];
    self.popoverVC.appDelegate = self;

    self.popover = [NSPopover new];
    self.popover.contentViewController = self.popoverVC;
    self.popover.behavior = NSPopoverBehaviorTransient;
    self.popover.animates = YES;
    self.popover.delegate = self;

    [self updateStatusBarDisplay];

    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver:self
                                                           selector:@selector(onSystemWake:)
                                                               name:NSWorkspaceDidWakeNotification
                                                             object:nil];

    [self scheduleRefreshTimer];
    [self fetchNow];
}

- (void)loadPersistedState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    self.barMode = [ud integerForKey:kPrefBarMode];
    NSInteger savedMin = [ud integerForKey:kPrefRefreshMin];
    self.refreshMinutes = (savedMin >= 2 && savedMin <= 60) ? savedMin : 5;
    self.sourceLabel = [ud stringForKey:kPrefSourceLabel] ?: @"";

    self.sshHost = [[ud stringForKey:kPrefSSHHost] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    NSString *savedPath = [[ud stringForKey:kPrefRemoteAgyPath] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.remoteAgyPath = savedPath.length ? savedPath : @"~/.local/bin/agy";
    self.accountLabel = [[ud stringForKey:kPrefAccountLabel] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    self.panelURL = [[ud stringForKey:kPrefPanelURL] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";

    double epoch = [ud doubleForKey:kPrefLastUpdated];
    if (epoch > 0) {
        self.lastUpdated = [NSDate dateWithTimeIntervalSince1970:epoch];
    }

    NSArray *raw = [ud arrayForKey:kPrefCachedItems];
    NSMutableArray<AGYQuotaItem *> *restored = [NSMutableArray array];
    if ([raw isKindOfClass:[NSArray class]]) {
        for (id obj in raw) {
            AGYQuotaItem *it = [AGYQuotaItem fromDictionary:obj];
            if (it) [restored addObject:it];
        }
    }
    self.items = restored;
}

- (void)savePersistedState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:self.barMode forKey:kPrefBarMode];
    [ud setInteger:self.refreshMinutes forKey:kPrefRefreshMin];
    [ud setObject:(self.sourceLabel ?: @"") forKey:kPrefSourceLabel];
    [ud setObject:(self.sshHost ?: @"") forKey:kPrefSSHHost];
    [ud setObject:(self.remoteAgyPath ?: @"~/.local/bin/agy") forKey:kPrefRemoteAgyPath];
    [ud setObject:(self.accountLabel ?: @"") forKey:kPrefAccountLabel];
    [ud setObject:(self.panelURL ?: @"") forKey:kPrefPanelURL];
    if (self.lastUpdated) [ud setDouble:[self.lastUpdated timeIntervalSince1970] forKey:kPrefLastUpdated];

    NSMutableArray *serialized = [NSMutableArray arrayWithCapacity:self.items.count];
    for (AGYQuotaItem *it in self.items) {
        [serialized addObject:[it toDictionary]];
    }
    [ud setObject:serialized forKey:kPrefCachedItems];
    [ud synchronize];
}

- (void)scheduleRefreshTimer {
    [self.refreshTimer invalidate];
    NSTimeInterval interval = MAX(2, self.refreshMinutes) * 60.0;
    self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:interval
                                                         target:self
                                                       selector:@selector(fetchNow)
                                                       userInfo:nil
                                                        repeats:YES];
}

- (void)onSystemWake:(NSNotification *)note {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self fetchNow];
    });
}

- (void)pushStateToPopover {
    if (!self.popover.isShown) return;
    [self.popoverVC refreshUIWithItems:self.items
                           lastUpdated:self.lastUpdated
                             isLoading:self.isFetching
                           sourceLabel:self.sourceLabel
                          accountLabel:self.accountLabel
                              panelURL:self.panelURL
                              errorMsg:self.lastError
                               barMode:self.barMode
                            refreshMin:self.refreshMinutes];
}

- (void)onStatusBarClick:(id)sender {
    NSEvent *event = [NSApp currentEvent];
    if (event.type == NSEventTypeRightMouseUp || (event.modifierFlags & NSEventModifierFlagControl)) {
        [self showContextMenu];
        return;
    }
    if (self.popover.isShown) {
        [self.popover performClose:sender];
    } else {
        NSStatusBarButton *btn = self.statusItem.button;
        [self.popover showRelativeToRect:btn.bounds ofView:btn preferredEdge:NSRectEdgeMinY];
        [self pushStateToPopover];
        [NSApp activateIgnoringOtherApps:YES];
    }
}

- (void)showContextMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"AGY Limit Bar"];

    NSMenuItem *rItem = [[NSMenuItem alloc] initWithTitle:AGYL(@"Refresh Now", @"Şimdi Yenile") action:@selector(fetchNow) keyEquivalent:@"r"];
    rItem.target = self;
    [menu addItem:rItem];

    NSMenuItem *sItem = [[NSMenuItem alloc] initWithTitle:AGYL(@"Settings...", @"Ayarlar...") action:@selector(openSettingsDialog) keyEquivalent:@","];
    sItem.target = self;
    [menu addItem:sItem];

    if (self.panelURL.length > 0) {
        NSMenuItem *pItem = [[NSMenuItem alloc] initWithTitle:AGYL(@"Open Dashboard", @"Paneli Aç") action:@selector(openPanel) keyEquivalent:@""];
        pItem.target = self;
        [menu addItem:pItem];
    }

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *qItem = [[NSMenuItem alloc] initWithTitle:AGYL(@"Quit", @"Çıkış") action:@selector(quitApp) keyEquivalent:@"q"];
    qItem.target = self;
    [menu addItem:qItem];

    NSStatusBarButton *btn = self.statusItem.button;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, btn.bounds.size.height + 4) inView:btn];
}

- (void)popoverDidShow:(NSNotification *)notification {
    [self.uiTickTimer invalidate];
    self.uiTickTimer = [NSTimer scheduledTimerWithTimeInterval:30.0
                                                        target:self
                                                      selector:@selector(pushStateToPopover)
                                                      userInfo:nil
                                                       repeats:YES];
}

- (void)popoverDidClose:(NSNotification *)notification {
    [self.uiTickTimer invalidate];
    self.uiTickTimer = nil;
}

- (void)updateStatusBarDisplay {
    NSStatusBarButton *btn = self.statusItem.button;
    if (!btn) return;

    AGYQuotaItem *g5 = AGYFindItem(self.items, @"gemini", @"five hour");
    AGYQuotaItem *gw = AGYFindItem(self.items, @"gemini", @"weekly");
    AGYQuotaItem *c5 = AGYFindItem(self.items, @"claude", @"five hour");
    AGYQuotaItem *cw = AGYFindItem(self.items, @"claude", @"weekly");

    NSInteger minPct = 100;
    BOOL hasData = (self.items.count > 0);
    for (AGYQuotaItem *it in self.items) {
        if (it.percent < minPct) minPct = it.percent;
    }

    NSString *text = @" AGY …";
    if (hasData) {
        NSInteger gShow = g5 ? g5.percent : (gw ? gw.percent : -1);
        NSInteger cShow = c5 ? c5.percent : (cw ? cw.percent : -1);

        if (self.barMode == 1) {
            NSString *g5s = g5 ? [NSString stringWithFormat:@"%ld", (long)g5.percent] : @"-";
            NSString *gws = gw ? [NSString stringWithFormat:@"%ld", (long)gw.percent] : @"-";
            text = [NSString stringWithFormat:@" G %@/%@%%", g5s, gws];
        } else if (self.barMode == 2) {
            text = [NSString stringWithFormat:@" %ld%%", (long)minPct];
        } else {
            NSString *gs = (gShow >= 0) ? [NSString stringWithFormat:@"%ld%%", (long)gShow] : @"—";
            NSString *cs = (cShow >= 0) ? [NSString stringWithFormat:@"%ld%%", (long)cShow] : @"—";
            text = [NSString stringWithFormat:@" G %@ · C %@", gs, cs];
        }
    } else if (self.lastError.length > 0) {
        text = @" AGY !";
    }

    if (@available(macOS 11.0, *)) {
        NSString *symName = (hasData && minPct < 20) || (!hasData && self.lastError.length > 0)
            ? @"exclamationmark.triangle.fill"
            : @"sparkles";
        NSImage *img = [NSImage imageWithSystemSymbolName:symName accessibilityDescription:@"AGY Limit Bar"];
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:12.5 weight:NSFontWeightMedium];
        img = [img imageWithSymbolConfiguration:cfg];
        img.template = YES;
        btn.image = img;
        btn.imagePosition = NSImageLeft;
    }

    NSDictionary *attrs = @{
        NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium]
    };
    btn.attributedTitle = [[NSAttributedString alloc] initWithString:text attributes:attrs];

    if (hasData) {
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        [parts addObject:AGYL(@"Antigravity Limits", @"Antigravity Limitleri")];
        if (g5) [parts addObject:[NSString stringWithFormat:@"Gemini 5h: %ld%%", (long)g5.percent]];
        if (gw) [parts addObject:[NSString stringWithFormat:@"Gemini %@: %ld%%", AGYL(@"Weekly", @"Haftalık"), (long)gw.percent]];
        if (c5) [parts addObject:[NSString stringWithFormat:@"Claude/GPT 5h: %ld%%", (long)c5.percent]];
        if (cw) [parts addObject:[NSString stringWithFormat:@"Claude/GPT %@: %ld%%", AGYL(@"Weekly", @"Haftalık"), (long)cw.percent]];
        btn.toolTip = [parts componentsJoinedByString:@"\n"];
    } else {
        btn.toolTip = AGYL(@"AGY Limit Bar — Click for details", @"AGY Limit Bar — Detaylar için tıklayın");
    }
}

- (NSString *)findLocalAgyPath {
    NSArray<NSString *> *candidates = @[
        [NSHomeDirectory() stringByAppendingPathComponent:@".local/bin/agy"],
        @"/opt/homebrew/bin/agy",
        @"/usr/local/bin/agy"
    ];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *path in candidates) {
        if ([fm isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

- (void)fetchNow {
    if (self.isFetching) return;
    self.isFetching = YES;
    [self pushStateToPopover];

    NSString *sshHostCopy = [self.sshHost copy];
    NSString *remotePathCopy = self.remoteAgyPath.length ? [self.remoteAgyPath copy] : @"~/.local/bin/agy";

    dispatch_async(self.fetchQueue, ^{
        NSString *localAgy = [self findLocalAgyPath];
        NSTask *task = [NSTask new];
        NSString *srcName = nil;

        if (sshHostCopy.length > 0) {
            if (!AGYIsValidSSHHost(sshHostCopy) || !AGYIsValidRemotePath(remotePathCopy)) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.isFetching = NO;
                    self.lastError = AGYL(
                        @"Invalid SSH host or remote agy path. Check Settings (⚙).",
                        @"Geçersiz SSH sunucu adı veya uzak agy yolu. Ayarları (⚙) kontrol edin."
                    );
                    [self updateStatusBarDisplay];
                    [self pushStateToPopover];
                });
                return;
            }
            task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/ssh"];
            NSString *remoteCmd = [NSString stringWithFormat:@"%@ usage", remotePathCopy];
            task.arguments = @[
                @"-o", @"ConnectTimeout=8",
                @"-o", @"BatchMode=yes",
                @"-o", @"StrictHostKeyChecking=accept-new",
                @"--",
                sshHostCopy,
                remoteCmd
            ];
            srcName = [NSString stringWithFormat:@"SSH · %@", sshHostCopy];
        } else if (localAgy) {
            task.executableURL = [NSURL fileURLWithPath:localAgy];
            task.arguments = @[@"usage"];
            srcName = AGYL(@"Local CLI", @"Yerel CLI");
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.isFetching = NO;
                self.lastError = AGYL(
                    @"Local 'agy' CLI not found. Install agy CLI or set an SSH host in Settings (⚙).",
                    @"Yerel 'agy' CLI bulunamadı. agy CLI kurun veya Ayarlar (⚙) bölümünden SSH sunucusu girin."
                );
                [self updateStatusBarDisplay];
                [self pushStateToPopover];
            });
            return;
        }

        NSPipe *outPipe = [NSPipe pipe];
        NSPipe *errPipe = [NSPipe pipe];
        task.standardOutput = outPipe;
        task.standardError = errPipe;

        NSError *launchErr = nil;
        BOOL started = [task launchAndReturnError:&launchErr];
        NSString *outStr = @"";
        NSString *errStr = @"";
        int exitCode = -1;

        if (started) {
            NSData *outData = [[outPipe fileHandleForReading] readDataToEndOfFile];
            NSData *errData = [[errPipe fileHandleForReading] readDataToEndOfFile];
            [task waitUntilExit];
            exitCode = task.terminationStatus;
            outStr = [[NSString alloc] initWithData:outData encoding:NSUTF8StringEncoding] ?: @"";
            errStr = [[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding] ?: @"";
        }

        NSArray<AGYQuotaItem *> *parsed = (exitCode == 0) ? AGYParseUsageOutput(outStr) : @[];

        dispatch_async(dispatch_get_main_queue(), ^{
            self.isFetching = NO;
            if (started && exitCode == 0 && parsed.count > 0) {
                self.items = parsed;
                self.lastUpdated = [NSDate date];
                self.sourceLabel = srcName;
                self.lastError = nil;
                [self savePersistedState];
            } else {
                NSString *trimmedErr = [errStr stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (!started && launchErr) {
                    self.lastError = [NSString stringWithFormat:@"%@: %@", AGYL(@"Launch error", @"Başlatma hatası"), launchErr.localizedDescription];
                } else if (trimmedErr.length > 0) {
                    NSArray *lines = [trimmedErr componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
                    self.lastError = [NSString stringWithFormat:@"%@: %@", AGYL(@"Fetch error", @"Bağlantı hatası"), lines.firstObject];
                } else {
                    self.lastError = AGYL(@"Could not parse quota output from agy usage.", @"agy usage çıktısı okunamadı.");
                }
            }

            [self updateStatusBarDisplay];
            [self pushStateToPopover];
        });
    });
}

- (void)openSettingsDialog {
    [self.popover performClose:nil];
    [NSApp activateIgnoringOtherApps:YES];

    NSAlert *alert = [NSAlert new];
    alert.messageText = AGYL(@"AGY Limit Bar Settings", @"AGY Limit Bar Ayarları");
    alert.informativeText = AGYL(
        @"Leave SSH Host empty to use the local 'agy' CLI on this Mac. To query a remote server over passwordless SSH, enter its SSH config host alias.",
        @"Bu Mac'teki yerel 'agy' CLI için SSH Sunucusu alanını boş bırakın. Uzak sunucudan şifresiz SSH ile çekmek için SSH host adını girin."
    );
    [alert addButtonWithTitle:AGYL(@"Save", @"Kaydet")];
    [alert addButtonWithTitle:AGYL(@"Cancel", @"İptal")];

    CGFloat w = 340.0;
    AGYFlippedView *box = [[AGYFlippedView alloc] initWithFrame:NSMakeRect(0, 0, w, 196)];

    NSTextField *(^addRow)(CGFloat, NSString *, NSString *, NSString *) = ^NSTextField *(CGFloat y, NSString *label, NSString *placeholder, NSString *value) {
        NSTextField *lbl = [NSTextField labelWithString:label];
        lbl.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightMedium];
        lbl.frame = NSMakeRect(0, y, w, 16);
        [box addSubview:lbl];

        NSTextField *tf = [[NSTextField alloc] initWithFrame:NSMakeRect(0, y + 18, w, 24)];
        tf.placeholderString = placeholder;
        tf.stringValue = value ?: @"";
        tf.font = [NSFont systemFontOfSize:12];
        [box addSubview:tf];
        return tf;
    };

    NSTextField *sshField = addRow(0,
        AGYL(@"Remote SSH Host (optional)", @"Uzak SSH Sunucusu (opsiyonel)"),
        @"e.g. my-server (leave blank for local agy CLI)",
        self.sshHost);

    NSTextField *pathField = addRow(50,
        AGYL(@"Remote agy CLI Path", @"Uzak agy CLI Yolu"),
        @"~/.local/bin/agy",
        self.remoteAgyPath);

    NSTextField *acctField = addRow(100,
        AGYL(@"Subtitle / Account Label (optional)", @"Alt Başlık / Hesap Etiketi (opsiyonel)"),
        @"e.g. Pro Plan",
        self.accountLabel);

    NSTextField *urlField = addRow(150,
        AGYL(@"Dashboard Link URL (optional)", @"Panel Linki URL (opsiyonel)"),
        @"https://...",
        self.panelURL);

    alert.accessoryView = box;
    [alert.window setInitialFirstResponder:sshField];

    NSModalResponse resp = [alert runModal];
    if (resp == NSAlertFirstButtonReturn) {
        self.sshHost = [sshField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *p = [pathField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        self.remoteAgyPath = p.length ? p : @"~/.local/bin/agy";
        self.accountLabel = [acctField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *candidateURL = [urlField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        self.panelURL = AGYIsValidHTTPURL(candidateURL) ? candidateURL : @"";
        [self savePersistedState];
        [self fetchNow];
    }
}

- (void)didSelectBarMode:(NSInteger)mode {
    self.barMode = mode;
    [self savePersistedState];
    [self updateStatusBarDisplay];
}

- (void)didSelectRefreshMinutes:(NSInteger)minutes {
    self.refreshMinutes = minutes;
    [self savePersistedState];
    [self scheduleRefreshTimer];
}

- (void)didToggleLaunchAtLogin:(BOOL)enabled {
    AGYSetLaunchAtLogin(enabled);
}

- (void)openPanel {
    if (!AGYIsValidHTTPURL(self.panelURL)) return;
    NSURL *url = [NSURL URLWithString:self.panelURL];
    if (!url) return;
    [self.popover performClose:nil];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)quitApp {
    [NSApp terminate:nil];
}

@end

// -----------------------------------------------------------------------------
// MARK: - Main Entrypoint
// -----------------------------------------------------------------------------

int main(int argc, const char * argv[]) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        AGYAppDelegate *delegate = [AGYAppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
