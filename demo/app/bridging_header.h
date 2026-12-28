#import <Foundation/Foundation.h>

// UI phases reported to SwiftUI. Keep in sync with content_view.swift.
typedef NS_ENUM(NSInteger, DemoPhase) {
    DemoPhaseIdle = 0,
    DemoPhaseKASLR = 1,
    DemoPhaseExploit = 2,
    DemoPhaseFind = 3,
    DemoPhaseRemoteCall = 4,   // remotecall'ing... (1/3)
    DemoPhaseDone = 5,
    DemoPhaseFailed = 6,
    DemoPhaseRemoteCall2 = 7,  // remotecall'ing... (2/3)
    DemoPhaseRemoteCall3 = 8,  // remotecall'ing... (3/3)
};

/// Runs KASLR + the kernel exploit (via the KRW engine) and then the RemoteCall
/// overlay demo.  Executes on a background queue; the block is called on that
/// queue and must hop to the main queue itself.
void RemoteCallRun(void (^phase)(DemoPhase phase));

/// Returns the full accumulated demo log (every DemoLog line, newline-joined),
/// so the UI can display it and copy it to the clipboard. A "DemoLogUpdated"
/// NSNotification is posted on the main queue whenever a line is appended.
NSString *DemoLogContents(void);

/// NO on an A14 offset-probe build (-DKRW_A14_DUMP_OFFSETS), so the app stays
/// open for its log to be copied; YES otherwise, where the normal RemoteCall
/// demo drops to the Home Screen and exits after it finishes.
BOOL DemoShouldSuspendOnDone(void);
