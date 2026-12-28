#import <Foundation/Foundation.h>

#import "krw.h"
#import "duo_worker_io.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT BOOL krw_duo_remotecall_milestone_is_supported(void);

// A failed worker request must not fall back to controller-local kernel I/O.
FOUNDATION_EXPORT BOOL krw_duo_attach_worker_io(
    RCDuoWorkerIO *io, NSError **error);
FOUNDATION_EXPORT void krw_duo_detach_worker_io(void);
FOUNDATION_EXPORT BOOL krw_duo_worker_io_quarantined(void);

FOUNDATION_EXPORT BOOL krw_duo_remote_call(
    void (^ _Nullable progress)(NSInteger stage),
    krw_log_block_t _Nullable logger,
    NSError **error);

// Read-only A14 (iPhone13,2 / 24A5390f) kernel-offset probe. Resolves our
// own proc/task/thread live through the PID hash and mach_*_self(), derives
// allproc, cross-checks the pointer-chase offsets, and dumps the raw struct
// bytes for the value offsets. Performs no kernel writes. Demo/bring-up use.
FOUNDATION_EXPORT BOOL krw_duo_dump_a14_offsets(krw_log_block_t _Nullable logger);

NS_ASSUME_NONNULL_END
