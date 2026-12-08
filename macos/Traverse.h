#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>

typedef struct { double x, y, width, height; } TRRect;
typedef struct { double middleX, middleY, firstX, secondX, firstY, secondY; } TRCuts;
typedef struct TRMotion TRMotion;

extern TRMotion *tr_motion_new(void);
extern void tr_motion_free(TRMotion *);
extern void tr_motion_reset(TRMotion *);
extern int tr_motion_add(TRMotion *, double, double);
extern int tr_action(int direction, int context, int mode, int grid);
extern TRCuts tr_default_cuts(void);
extern TRRect tr_grid_frame(TRRect, int action, int grid, double gap, TRCuts);
extern TRRect tr_project_frame(TRRect window, TRRect source, TRRect destination);
extern int tr_neighbor(TRRect source, const TRRect *destinations, size_t count, int action);

enum {
    TRFill = 1, TRLeft, TRRight, TRTopLeft, TRTopRight, TRBottomLeft, TRBottomRight,
    TRMinimize, TRTop, TRBottom, TRFullScreen, TRClose, TRRestore,
    TRScreenUp = 20, TRScreenRight, TRScreenDown, TRScreenLeft,
    TRSpaceLeft, TRSpaceRight, TRMoveToSpaceLeft, TRMoveToSpaceRight, TRMissionControl,
    TRDockShow = 30, TRDockHide, TRDockPrevious, TRDockNext, TRDockQuit,
    TRGridBase = 100
};

NS_INLINE TRRect TRFromCGRect(CGRect rect) {
    return (TRRect){rect.origin.x, rect.origin.y, rect.size.width, rect.size.height};
}
NS_INLINE CGRect TRToCGRect(TRRect rect) {
    return CGRectMake(rect.x, rect.y, rect.width, rect.height);
}

typedef NS_ENUM(NSInteger, TRSurface) { TRWindowSurface = 1, TRDockSurface, TRMenuSurface };
@interface TRTarget : NSObject
@property(nonatomic) TRSurface surface;
@property(nonatomic) pid_t pid;
@property(nonatomic) CGPoint anchor;
@property(nonatomic, strong) id element;
@property(nonatomic, strong) NSRunningApplication *application;
@end

@interface TRWindowManager : NSObject
@property(nonatomic) NSInteger grid;
@property(nonatomic) CGFloat gap;
@property(nonatomic) BOOL previewEnabled;
@property(nonatomic, copy) void (^feedback)(NSString *);
- (TRTarget *)targetAtPoint:(CGPoint)point anywhere:(BOOL)anywhere dock:(BOOL)dock menu:(BOOL)menu;
- (TRTarget *)frontTarget;
- (void)preview:(NSInteger)action target:(TRTarget *)target;
- (void)hidePreview;
- (void)perform:(NSInteger)action target:(TRTarget *)target;
- (void)showDividers;
- (void)hideDividers;
@end

@interface TRInput : NSObject
@property(nonatomic) BOOL swipes;
@property(nonatomic) BOOL pinches;
@property(nonatomic) BOOL dock;
@property(nonatomic) BOOL menuBar;
@property(nonatomic) BOOL shortcuts;
@property(nonatomic) BOOL reverseHorizontal;
@property(nonatomic) BOOL reverseVertical;
@property(nonatomic) NSInteger keys;
@property(nonatomic, readonly) BOOL monitoring;
- (instancetype)initWithManager:(TRWindowManager *)manager;
- (BOOL)start;
- (void)stop;
@end
