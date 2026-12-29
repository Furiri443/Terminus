#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Minimal read-only HTTP file server for diagnostic file retrieval over the
// local network (A14 HWX carrier dump bring-up). Serves one root directory:
// GET / lists it, GET /<file> downloads a file in it (no path traversal), and
// GET /log returns the in-app log. Bring-up use only; start it only behind the
// dump build flag.
@interface DemoHTTPServer : NSObject

+ (instancetype)sharedServer;

// Starts serving `rootDirectory` on the first free port at or after `port`.
// `logProvider` supplies the text served at /log (may be nil). Returns a base
// URL string reachable from the LAN (http://<device-ip>:<port>/), or nil with
// *error. Calling again while running returns the existing URL.
- (nullable NSString *)startOnPort:(uint16_t)port
                     rootDirectory:(NSString *)rootDirectory
                       logProvider:(NSString *_Nullable (^_Nullable)(void))logProvider
                             error:(NSError **)error;

- (void)stop;

@end

NS_ASSUME_NONNULL_END
