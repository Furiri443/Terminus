#import "krw_api_internal.h"
#import "krw_private.h"
#import <CommonCrypto/CommonCrypto.h>

#pragma mark - Diagnostic HWX carrier dump (A14 bring-up)

@implementation KRWContext (KRWDump)

static NSString *KRWDumpSHA256Hex(NSData *data) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
#pragma clang diagnostic pop
    NSMutableString *hex =
        [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; ++i) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

static NSString *KRWDumpHeaderHex(NSData *data) {
    // beefface magic (off0), 0x80 (off4), subtype (off8), spare (off12).
    if (data.length < 16) return @"(short)";
    const uint8_t *b = data.bytes;
    uint32_t w0, w1, w2, w3;
    memcpy(&w0, b + 0, 4);
    memcpy(&w1, b + 4, 4);
    memcpy(&w2, b + 8, 4);
    memcpy(&w3, b + 12, 4);
    return [NSString stringWithFormat:@"%08x %08x %08x %08x", w0, w1, w2, w3];
}

- (NSString *)dumpCompiledCarriersToDirectory:(NSURL *)directory
                                        error:(NSError **)error {
    if (!self.ready) {
        if (error) {
            *error = [NSError errorWithDomain:@"Terminus.krw.dump" code:1
                userInfo:@{NSLocalizedDescriptionKey:
                    @"HWX dump requested before KRW is ready"}];
        }
        return nil;
    }
    // A ready context has already loaded and verified every carrier template
    // during initialization; the dump only reads them.
    const char *architecture =
        _target.cloneArchitecture ? _target.cloneArchitecture : "none";
    NSFileManager *fileManager = NSFileManager.defaultManager;
    NSError *dirError = nil;
    if (![fileManager createDirectoryAtURL:directory
               withIntermediateDirectories:YES attributes:nil
                                     error:&dirError]) {
        if (error) *error = dirError;
        return nil;
    }

    // Each carrier operation and the template the live path feeds it. The
    // clone compiler re-targets each to the device architecture; dumping all
    // of them in one pass yields the full H-generation carrier set at once.
    struct {
        KRWModelOperation operation;
        NSString *name;
        NSData *template;
    } entries[] = {
        {KRWModelOperationZero, @"zero", _zeroTemplate},
        {KRWModelOperationMaximum, @"max", _writeTemplate},
        {KRWModelOperationExactWrite, @"exact", _exactWriteTemplate},
        {KRWModelOperationRead, @"read", _readTemplate},
    };

    NSMutableString *manifest = [NSMutableString string];
    [manifest appendFormat:@"# Terminus HWX carrier dump\n"];
    [manifest appendFormat:@"arch=%s subtype=%u slide=0x%llx base=0x%llx\n\n",
        architecture, (unsigned)_target.hwxCPUSubtype, self.slide,
        self.runtimeKernelBase];

    NSUInteger ok = 0, failed = 0;
    for (size_t i = 0; i < sizeof(entries) / sizeof(entries[0]); ++i) {
        NSString *op = entries[i].name;
        NSData *input = entries[i].template;
        if (!input.length) {
            [manifest appendFormat:@"[%@] no template loaded\n", op];
            [self emit:[NSString stringWithFormat:
                @"A14HWX %@: no template loaded", op]];
            failed++;
            continue;
        }

        // Input template (pre-compile seed, as bundled).
        NSURL *inputURL = [directory URLByAppendingPathComponent:
            [NSString stringWithFormat:@"%@.input.hwx", op]];
        [input writeToURL:inputURL options:NSDataWritingAtomic error:nil];
        [manifest appendFormat:
            @"[%@] input   len=%lu sha=%@ hdr=%@\n", op,
            (unsigned long)input.length, KRWDumpSHA256Hex(input),
            KRWDumpHeaderHex(input)];

        // Freshly compiled-on-device carrier for this architecture.
        NSError *compileError = nil;
        NSData *compiled = [_transport compiledCarrierDataForTemplate:input
                                                            operation:entries[i].operation
                                                                error:&compileError];
        if (!compiled.length) {
            [manifest appendFormat:@"[%@] compiled FAILED: %@\n\n", op,
                compileError.localizedDescription ?: @"unknown"];
            [self emit:[NSString stringWithFormat:
                @"A14HWX %@: compile failed: %@", op,
                compileError.localizedDescription ?: @"unknown"]];
            failed++;
            continue;
        }
        NSURL *outURL = [directory URLByAppendingPathComponent:
            [NSString stringWithFormat:@"%@.compiled.%s.hwx", op, architecture]];
        [compiled writeToURL:outURL options:NSDataWritingAtomic error:nil];
        [manifest appendFormat:
            @"[%@] compiled len=%lu sha=%@ hdr=%@\n\n", op,
            (unsigned long)compiled.length, KRWDumpSHA256Hex(compiled),
            KRWDumpHeaderHex(compiled)];
        [self emit:[NSString stringWithFormat:
            @"A14HWX %@: input %lu (%@...) -> compiled %lu (%@...) hdr[%@]",
            op, (unsigned long)input.length,
            [KRWDumpSHA256Hex(input) substringToIndex:12],
            (unsigned long)compiled.length,
            [KRWDumpSHA256Hex(compiled) substringToIndex:12],
            KRWDumpHeaderHex(compiled)]];
        ok++;
    }

    NSURL *manifestURL =
        [directory URLByAppendingPathComponent:@"manifest.txt"];
    [manifest writeToURL:manifestURL atomically:YES
                encoding:NSUTF8StringEncoding error:nil];

    return [NSString stringWithFormat:
        @"HWX dump: %lu compiled, %lu failed -> %@",
        (unsigned long)ok, (unsigned long)failed, directory.path];
}

@end

#pragma mark - Bundled demo operations

int krw_kread_bulk_session_begin(void) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context.primitiveActive) {
            return KRWAPISetError(KRWStatusNotReady,
                @"bulk session requested before KRW initialization");
        }
        NSError *error = nil;
        if (![context beginBulkReadSessionWithError:&error]) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                error.localizedDescription ?: @"bulk session begin failed");
        }
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_kread_bulk_session_end(void) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context) {
            return KRWAPISetError(KRWStatusNotReady,
                @"bulk cleanup requested without a context");
        }
        NSError *error = nil;
        BOOL ended = [context endBulkReadSessionWithError:&error];
        if (!ended) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                error.localizedDescription ?: @"bulk session cleanup failed");
        }
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_kmax64(uint64_t address, uint64_t value) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context.primitiveActive) {
            return KRWAPISetError(KRWStatusNotReady, @"kmax64 before krw_init");
        }
        if ([context isStableSocketCarrierActive] &&
            !context.isBulkReadSessionActive) {
            return KRWAPISetError(KRWStatusInvalidArgument,
                @"atomic kmax64 requires an open Demo bulk session");
        }
        NSError *error = nil;
        if (![context write64MaxAtAddress:address value:value
                                loadResult:NULL error:&error]) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                [NSString stringWithFormat:@"kmax64 %@ failed: %@",
                    KRWHex64(address),
                    error.localizedDescription ?: context.lastError]);
        }
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_kwrite64_exact(uint64_t address, uint64_t value) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context.primitiveActive) {
            return KRWAPISetError(KRWStatusNotReady,
                                  @"kwrite64_exact before krw_init");
        }
        if ([context isStableSocketCarrierActive]) {
            return krw_kwritebuf(address, &value, sizeof(value));
        }
        NSError *error = nil;
        if (![context write64ExactAtAddress:address value:value error:&error]) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                [NSString stringWithFormat:@"kwrite64_exact %@ failed: %@",
                    KRWHex64(address),
                    error.localizedDescription ?: context.lastError]);
        }
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_transport_quiesce(uint32_t timeout_ms) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context) {
            return KRWAPISetError(KRWStatusNotReady,
                @"transport quiesce requested without a context");
        }
        NSError *error = nil;
        NSTimeInterval timeout = (NSTimeInterval)timeout_ms / 1000.0;
        if (![context quiesceTransportWithTimeout:timeout error:&error]) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                error.localizedDescription ?: @"ANE unload drain failed");
        }
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_kwrite64_observed(uint64_t address, uint64_t value) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        int status = KRWAPIValidateBuffer(address, &value, sizeof(value),
                                          @"kwrite64_observed");
        if (status != KRWStatusOK) return status;
        if ((address & 7) != 0) {
            return KRWAPISetError(KRWStatusInvalidArgument,
                @"kwrite64_observed requires an aligned 8-byte address");
        }
        if (!context.isBulkReadSessionActive) {
            return KRWAPISetError(KRWStatusNotReady,
                @"kwrite64_observed requires an open bulk session");
        }
        NSError *error = nil;
        if (![context observedWrite64AtAddress:address value:value
                                          error:&error]) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                [NSString stringWithFormat:
                    @"kwrite64_observed %@ failed: %@", KRWHex64(address),
                    error.localizedDescription ?: context.lastError]);
        }
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_dump_compiled_hwx(const char *directory) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context.primitiveActive) {
            return KRWAPISetError(KRWStatusNotReady,
                @"HWX dump requested before KRW initialization");
        }
        if (!directory || directory[0] == '\0') {
            return KRWAPISetError(KRWStatusInvalidArgument,
                @"HWX dump requires an output directory");
        }
        NSURL *url = [NSURL fileURLWithPath:@(directory) isDirectory:YES];
        NSError *error = nil;
        NSString *summary = [context dumpCompiledCarriersToDirectory:url
                                                               error:&error];
        if (!summary) {
            return KRWAPISetError(KRWStatusPrimitiveFailed,
                [NSString stringWithFormat:@"HWX dump failed: %@",
                    error.localizedDescription ?: context.lastError]);
        }
        KRWAPIClearError();
        [context emit:summary];
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}

int krw_probe_zero_fault(void) {
    NSRecursiveLock *lock = KRWAPILock();
    [lock lock];
    @try {
        KRWContext *context = KRWAPIContext();
        if (!context.primitiveActive) {
            return KRWAPISetError(KRWStatusNotReady,
                @"zero-fault probe requested before KRW initialization");
        }
        // Zeroing one word of the carrier's own derived scratch is safe: the
        // redirect scratch is re-published per operation, and on a device
        // where the load is rejected (the case under study) no store happens.
        uint64_t address = context.scratchAddress;
        NSError *error = nil;
        BOOL ok = [context zero64AtAddress:address error:&error];
        [context emit:[NSString stringWithFormat:
            @"A14ZERO: zero64(scratch=%@) ok=%d%@", KRWHex64(address), ok,
            ok ? @"" : [NSString stringWithFormat:@" :: %@",
                error.localizedDescription ?: context.lastError]]];
        KRWAPIClearError();
        return KRWStatusOK;
    } @finally {
        [lock unlock];
    }
}
