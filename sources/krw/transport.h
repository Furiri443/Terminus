#import <Foundation/Foundation.h>
#import "target.h"

NS_ASSUME_NONNULL_BEGIN

// Identifies the model behavior that the transport must account for. Read
// models have a different retry rule during socket-carrier setup because a
// rejected load can still complete its mapped store.
typedef NS_ENUM(NSUInteger, KRWModelOperation) {
    KRWModelOperationZero,
    KRWModelOperationMaximum,
    KRWModelOperationExactWrite,
    KRWModelOperationRead,
};

@interface KRWModelLoadResult : NSObject
@property(nonatomic) BOOL loaded;
@property(nonatomic) BOOL exceptionRaised;
@property(nonatomic) uint64_t programHandle;
@property(nonatomic) uint32_t numInputs;
@property(nonatomic) uint32_t numOutputs;
@property(nonatomic, copy) NSString *errorChain;
@property(nonatomic, strong, nullable) NSError *loadError;
@end

@interface KRWTransport : NSObject

- (BOOL)startForTarget:(const KRWTarget *)target error:(NSError **)error;
- (nullable KRWModelLoadResult *)loadModelData:(NSData *)data
                                     operation:(KRWModelOperation)operation
                                         error:(NSError **)error;

// Diagnostic bring-up only. Compiles the fixed clone MLIR for the active
// architecture with `templateData` as the ANECIR seed and returns the freshly
// compiled carrier program the ANE compiler emitted on this device, without
// loading or exercising it. Valid only on a target that uses the on-device
// clone transport (cloneArchitecture != NULL). Returns nil with *error set
// when the target is not a clone target or the compile cannot be read back.
- (nullable NSData *)compiledCarrierDataForTemplate:(NSData *)templateData
                                          operation:(KRWModelOperation)operation
                                              error:(NSError **)error;
- (BOOL)acknowledgeObservedLoadResult:(KRWModelLoadResult *)result
                                error:(NSError **)error;
- (void)setStopReadRetriesAfterObservedStore:(BOOL)enabled;
- (BOOL)drainPendingUnloadsWithTimeout:(NSTimeInterval)timeout
                                 error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
