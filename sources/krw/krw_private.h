#import "krw.h"

NS_ASSUME_NONNULL_BEGIN

// Demo-only carrier controls. Bulk begin and end must remain paired. On a
// socket target, the pair temporarily uses the acknowledged ANE cache and
// restores the socket before it returns to normal buffer reads and writes.
FOUNDATION_EXPORT int krw_kread_bulk_session_begin(void);
FOUNDATION_EXPORT int krw_kread_bulk_session_end(void);
FOUNDATION_EXPORT int krw_kwrite64_observed(uint64_t kaddr, uint64_t value);
FOUNDATION_EXPORT int krw_kmax64(uint64_t kaddr, uint64_t value);
FOUNDATION_EXPORT int krw_kwrite64_exact(uint64_t kaddr, uint64_t value);
FOUNDATION_EXPORT int krw_transport_quiesce(uint32_t timeout_ms);

// Diagnostic bring-up only. With the clone-transport carrier live, compiles
// every carrier template for the device architecture on device and writes the
// input and compiled HWX programs (plus a manifest) into `directory`. Use it
// to recover the real H-generation carrier set for a new device.
FOUNDATION_EXPORT int krw_dump_compiled_hwx(const char *directory);

// Diagnostic bring-up only. Runs one zero64 against the carrier's own scratch
// and logs the full ANE load verdict (code/underlying/stage/userInfo) so a new
// ANE generation's zero-redirect rejection can be characterized.
FOUNDATION_EXPORT int krw_probe_zero_fault(void);

NS_ASSUME_NONNULL_END
