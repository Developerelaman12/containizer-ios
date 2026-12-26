// What an iPhone has and the simulator lacks. The engine uses it only for games with Direct3D.
#import <Metal/Metal.h>

#define STAND_IN(name) \
    __attribute__((objc_runtime_name(#name))) @interface Simulator##name : NSObject @end \
    @implementation Simulator##name \
    + (BOOL)supportsDevice:(id<MTLDevice>)device { return NO; } \
    @end

STAND_IN(MTLFXSpatialScalerDescriptor)
STAND_IN(MTLFXTemporalScalerDescriptor)
STAND_IN(MTLFXFrameInterpolatorDescriptor)
STAND_IN(MTLSharedTextureHandle)

@interface NSObject (Simulator) @end
@implementation NSObject (Simulator)
// project-engine-simulator.yml has another name for the second part everywhere else.
#undef afterMinimumDuration
- (void)presentDrawable:(id<MTLDrawable>)drawable afterMinimumDuration:(CFTimeInterval)duration {
    [(id<MTLCommandBuffer>)self presentDrawable:drawable];
}
@end
