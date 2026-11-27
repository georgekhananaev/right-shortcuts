// Makes sure windows can be captured at double resolution, which the store's pictures need.
// On a Mac whose display is already high resolution it does nothing. Otherwise it adds a temporary
// high-resolution display of the same size in points, so no window moves, and removes it on exit.
//
// Usage: sharp-display      Prints "ready" once captures will be sharp, then waits for end of input.
//
// The temporary display uses CoreGraphics' CGVirtualDisplay classes, which Apple doesn't document.
#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (nonatomic) unsigned int hiDPI;
@property (nonatomic, copy) NSArray<CGVirtualDisplayMode *> *modes;
@end

@interface CGVirtualDisplayDescriptor : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int vendorID;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int serialNum;
@property (nonatomic, strong) dispatch_queue_t queue;
@end

@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

static CGVirtualDisplay *makeDisplay(NSUInteger width, NSUInteger height) {
    CGVirtualDisplayDescriptor *descriptor = [[CGVirtualDisplayDescriptor alloc] init];
    descriptor.name = @"Right Shortcuts Pictures";
    descriptor.maxPixelsWide = (unsigned int)width * 2;
    descriptor.maxPixelsHigh = (unsigned int)height * 2;
    descriptor.sizeInMillimeters = CGSizeMake(width * 0.25, height * 0.25);
    descriptor.vendorID = 0x5253;
    descriptor.productID = 0x5043;
    descriptor.serialNum = 1;
    descriptor.queue = dispatch_get_main_queue();
    CGVirtualDisplay *display = [[CGVirtualDisplay alloc] initWithDescriptor:descriptor];

    CGVirtualDisplaySettings *settings = [[CGVirtualDisplaySettings alloc] init];
    settings.hiDPI = 1;
    settings.modes = @[[[CGVirtualDisplayMode alloc] initWithWidth:width height:height refreshRate:60]];
    return [display applySettings:settings] ? display : nil;
}

int main(void) {
    @autoreleasepool {
        CGVirtualDisplay *display = nil;
        if (NSScreen.mainScreen.backingScaleFactor < 2) {
            NSSize size = NSScreen.mainScreen.frame.size;
            display = makeDisplay((NSUInteger)size.width, (NSUInteger)size.height);
            if (display == nil) { fprintf(stderr, "The temporary display couldn't be made.\n"); return 1; }
            // The window server needs a moment to bring the new display in.
            [NSThread sleepForTimeInterval:2.5];
        }
        printf("ready\n");
        fflush(stdout);
        char buffer[16];
        while (read(STDIN_FILENO, buffer, sizeof(buffer)) > 0) {}
        display = nil;
    }
    return 0;
}
