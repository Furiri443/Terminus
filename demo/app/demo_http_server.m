#import "demo_http_server.h"

#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>

@implementation DemoHTTPServer {
    int _listenFD;
    uint16_t _port;
    NSString *_root;
    NSString *(^_logProvider)(void);
    dispatch_queue_t _acceptQueue;
    dispatch_queue_t _connQueue;
    dispatch_source_t _acceptSource;
    NSString *_baseURL;
}

+ (instancetype)sharedServer {
    static DemoHTTPServer *server;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ server = [DemoHTTPServer new]; });
    return server;
}

- (instancetype)init {
    if ((self = [super init])) {
        _listenFD = -1;
        _acceptQueue = dispatch_queue_create("Terminus.http.accept",
            DISPATCH_QUEUE_SERIAL);
        _connQueue = dispatch_queue_create("Terminus.http.conn",
            DISPATCH_QUEUE_CONCURRENT);
    }
    return self;
}

// The device's primary Wi-Fi IPv4 address (en0), for the printed URL.
static NSString *DemoWiFiIPv4(void) {
    struct ifaddrs *addrs = NULL;
    if (getifaddrs(&addrs) != 0 || !addrs) return nil;
    NSString *result = nil;
    for (struct ifaddrs *ifa = addrs; ifa; ifa = ifa->ifa_next) {
        if (!ifa->ifa_addr || ifa->ifa_addr->sa_family != AF_INET) continue;
        if (!(ifa->ifa_flags & IFF_UP) || (ifa->ifa_flags & IFF_LOOPBACK)) {
            continue;
        }
        NSString *name = @(ifa->ifa_name);
        if (![name isEqualToString:@"en0"]) continue;
        char buffer[INET_ADDRSTRLEN] = {0};
        struct sockaddr_in *sin = (struct sockaddr_in *)ifa->ifa_addr;
        if (inet_ntop(AF_INET, &sin->sin_addr, buffer, sizeof(buffer))) {
            result = @(buffer);
            break;
        }
    }
    freeifaddrs(addrs);
    return result;
}

- (NSString *)startOnPort:(uint16_t)port
            rootDirectory:(NSString *)rootDirectory
              logProvider:(NSString *(^)(void))logProvider
                    error:(NSError **)error {
    @synchronized (self) {
        if (_listenFD >= 0) return _baseURL;
        _root = [rootDirectory copy];
        _logProvider = [logProvider copy];

        int fd = socket(AF_INET, SOCK_STREAM, 0);
        if (fd < 0) {
            if (error) *error = [NSError errorWithDomain:@"Terminus.http"
                code:1 userInfo:@{NSLocalizedDescriptionKey:
                    @"socket() failed"}];
            return nil;
        }
        int yes = 1;
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

        uint16_t bound = 0;
        for (uint16_t candidate = port; candidate < port + 16; ++candidate) {
            struct sockaddr_in addr = {0};
            addr.sin_family = AF_INET;
            addr.sin_addr.s_addr = htonl(INADDR_ANY);
            addr.sin_port = htons(candidate);
            if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
                bound = candidate;
                break;
            }
        }
        if (bound == 0 || listen(fd, 8) != 0) {
            close(fd);
            if (error) *error = [NSError errorWithDomain:@"Terminus.http"
                code:2 userInfo:@{NSLocalizedDescriptionKey:
                    @"bind/listen failed on all candidate ports"}];
            return nil;
        }

        _listenFD = fd;
        _port = bound;
        NSString *ip = DemoWiFiIPv4() ?: @"<device-ip>";
        _baseURL = [NSString stringWithFormat:@"http://%@:%u/", ip, bound];

        __weak typeof(self) weakSelf = self;
        _acceptSource = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,
            (uintptr_t)fd, 0, _acceptQueue);
        dispatch_source_set_event_handler(_acceptSource, ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            int client = accept(fd, NULL, NULL);
            if (client < 0) return;
            dispatch_async(strongSelf->_connQueue, ^{
                [strongSelf handleConnection:client];
            });
        });
        dispatch_resume(_acceptSource);
        return _baseURL;
    }
}

- (void)stop {
    @synchronized (self) {
        if (_acceptSource) {
            dispatch_source_cancel(_acceptSource);
            _acceptSource = nil;
        }
        if (_listenFD >= 0) {
            close(_listenFD);
            _listenFD = -1;
        }
        _baseURL = nil;
    }
}

#pragma mark - Connection handling

static BOOL DemoWriteAll(int fd, const void *bytes, size_t length) {
    const uint8_t *cursor = bytes;
    size_t remaining = length;
    while (remaining > 0) {
        ssize_t written = send(fd, cursor, remaining, 0);
        if (written <= 0) return NO;
        cursor += written;
        remaining -= (size_t)written;
    }
    return YES;
}

static void DemoSendResponse(int fd, NSInteger status, NSString *statusText,
                             NSString *contentType, NSData *body) {
    NSString *header = [NSString stringWithFormat:
        @"HTTP/1.1 %ld %@\r\n"
        @"Content-Type: %@\r\n"
        @"Content-Length: %lu\r\n"
        @"Connection: close\r\n"
        @"Access-Control-Allow-Origin: *\r\n"
        @"\r\n",
        (long)status, statusText, contentType,
        (unsigned long)body.length];
    NSData *headerData = [header dataUsingEncoding:NSUTF8StringEncoding];
    if (DemoWriteAll(fd, headerData.bytes, headerData.length) &&
        body.length) {
        DemoWriteAll(fd, body.bytes, body.length);
    }
}

- (void)handleConnection:(int)fd {
    // Read the request head (up to the blank line), bounded.
    NSMutableData *request = [NSMutableData data];
    uint8_t buffer[2048];
    BOOL haveHead = NO;
    while (request.length < 16384) {
        ssize_t got = recv(fd, buffer, sizeof(buffer), 0);
        if (got <= 0) break;
        [request appendBytes:buffer length:(NSUInteger)got];
        NSData *marker = [@"\r\n\r\n"
            dataUsingEncoding:NSUTF8StringEncoding];
        if ([request rangeOfData:marker options:0
                           range:NSMakeRange(0, request.length)].location
                != NSNotFound) {
            haveHead = YES;
            break;
        }
    }

    NSString *path = nil;
    if (haveHead) {
        NSString *head = [[NSString alloc] initWithData:request
            encoding:NSUTF8StringEncoding];
        NSString *firstLine = [[head componentsSeparatedByString:@"\r\n"]
            firstObject];
        NSArray<NSString *> *parts =
            [firstLine componentsSeparatedByString:@" "];
        if (parts.count >= 2 && [parts[0] isEqualToString:@"GET"]) {
            path = [parts[1] stringByRemovingPercentEncoding] ?: parts[1];
        }
    }

    if (!path) {
        DemoSendResponse(fd, 400, @"Bad Request", @"text/plain",
            [@"bad request" dataUsingEncoding:NSUTF8StringEncoding]);
        close(fd);
        return;
    }

    // Strip a query string.
    NSRange query = [path rangeOfString:@"?"];
    if (query.location != NSNotFound) {
        path = [path substringToIndex:query.location];
    }

    if ([path isEqualToString:@"/"]) {
        [self serveIndexToFD:fd];
    } else if ([path isEqualToString:@"/log"]) {
        NSString *log = _logProvider ? (_logProvider() ?: @"") : @"";
        DemoSendResponse(fd, 200, @"OK", @"text/plain; charset=utf-8",
            [log dataUsingEncoding:NSUTF8StringEncoding]);
    } else {
        [self serveFileForPath:path toFD:fd];
    }
    close(fd);
}

- (void)serveIndexToFD:(int)fd {
    NSArray<NSString *> *files = [NSFileManager.defaultManager
        contentsOfDirectoryAtPath:_root error:nil];
    NSMutableString *html = [NSMutableString string];
    [html appendString:@"<!doctype html><meta charset=utf-8>"
                       @"<title>Terminus dump</title>"
                       @"<h2>Terminus HWX dump</h2><ul>"];
    [html appendString:@"<li><a href=\"/log\">log</a></li>"];
    for (NSString *name in [files sortedArrayUsingSelector:
             @selector(compare:)]) {
        [html appendFormat:@"<li><a href=\"/%@\">%@</a></li>", name, name];
    }
    [html appendString:@"</ul>"];
    DemoSendResponse(fd, 200, @"OK", @"text/html; charset=utf-8",
        [html dataUsingEncoding:NSUTF8StringEncoding]);
}

- (void)serveFileForPath:(NSString *)path toFD:(int)fd {
    // Only a bare filename directly in the root is allowed.
    NSString *name = [path hasPrefix:@"/"] ? [path substringFromIndex:1]
                                           : path;
    BOOL unsafe = name.length == 0 ||
        [name containsString:@"/"] ||
        [name containsString:@".."] ||
        [name hasPrefix:@"."];
    NSString *full = unsafe ? nil :
        [_root stringByAppendingPathComponent:name];
    BOOL isDir = NO;
    if (!full || ![NSFileManager.defaultManager fileExistsAtPath:full
                                                     isDirectory:&isDir] ||
        isDir) {
        DemoSendResponse(fd, 404, @"Not Found", @"text/plain",
            [@"not found" dataUsingEncoding:NSUTF8StringEncoding]);
        return;
    }
    NSData *body = [NSData dataWithContentsOfFile:full];
    if (!body) {
        DemoSendResponse(fd, 500, @"Internal Server Error", @"text/plain",
            [@"read failed" dataUsingEncoding:NSUTF8StringEncoding]);
        return;
    }
    DemoSendResponse(fd, 200, @"OK", @"application/octet-stream", body);
}

@end
