#ifndef KRW_REMOTECALL_OFFSETS_24A94425_H
#define KRW_REMOTECALL_OFFSETS_24A94425_H

#include <dispatch/dispatch.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/sysctl.h>

/*
 * iPhone19,4 / 24A94425 only.
 *
 * Every value below was checked in the exact full-fileset IDA database for
 * kernelcache.release.iPhone19,4.  This table is intentionally separate from
 * the older 24B156 preflight layout.
 */
typedef struct {
    uint64_t allproc;
    uint64_t pid_hash_descriptor;

    uint32_t proc_list_next;
    uint32_t proc_pid;
    uint32_t proc_name;
    uint32_t proc_task;
    uint32_t proc_pid_hash_link;

    uint32_t task_threads;
    uint32_t task_itk_space;
    uint32_t task_exc_guard;
    uint32_t task_shared_region_slide;

    uint32_t thread_task_threads;
    uint32_t thread_t_tro;
    uint32_t thread_options;
    uint32_t thread_machine_flags;
    uint32_t thread_machine_kstackptr;
    uint32_t thread_rop_pid;
    uint32_t thread_jop_pid;
    uint32_t thread_mutex_lck_mtx_data;
    uint32_t thread_ctid;
    uint32_t thread_mach_exc_os_reason;
    uint32_t thread_mach_exc_code;
    uint32_t thread_ast;

    uint32_t thread_ro_owner;
    uint32_t thread_ro_task;
    uint32_t thread_ro_exc_actions;

    uint32_t arm_kernel_saved_state_sp;

    uint32_t ipc_space_table;
    uint32_t ipc_entry_object;
    uint32_t ipc_entry_size;
    uint32_t ipc_port_kobject;
} KRWDuoRemoteCallOffsets;

static const KRWDuoRemoteCallOffsets kKRWDuoRemoteCallOffsets24A94425 = {
    /* proc_iterate / proc_find. */
    .allproc = 0xfffffe000b7cc840ULL,
    .pid_hash_descriptor = 0xfffffe000b883948ULL,

    .proc_list_next = 0x0,
    .proc_pid = 0x60,
    /* 0xfffffe000b11cdfc / 0xfffffe000b11ce40. */
    .proc_name = 0x56d,
    .proc_task = 0x768,
    .proc_pid_hash_link = 0xa0,

    /* Thread insertion at 0xfffffe000ac5cdcc. */
    .task_threads = 0x50,
    .task_itk_space = 0x310,
    .task_exc_guard = 0x614,
    /* task_exc_guard is followed by mach_header_vm_address, the I/O and
     * frozen-cseg queue heads, donates_own_pages, then this cached slide. */
    .task_shared_region_slide = 0x644,
    .thread_task_threads = 0x418,
    .thread_t_tro = 0x428,
    .thread_options = 0xc8,
    /* machine_thread_state_convert_{to,from}_user at
     * 0xfffffe000ad9a820 / 0xfffffe000ad9a4b0 tests bit 0 here before
     * touching the opaque ARM_THREAD_STATE64 pointer fields. */
    .thread_machine_flags = 0x100,
    /* machine_switch_context at 0xfffffe000ab842c8. */
    .thread_machine_kstackptr = 0x150,
    /* machine_thread_create at 0xfffffe000ad97e10. */
    .thread_rop_pid = 0x1d0,
    .thread_jop_pid = 0x1d8,
    /* thread_set_exception_ports lock at 0xfffffe000ac06f1c. */
    .thread_mutex_lck_mtx_data = 0x450,
    .thread_ctid = 0x500,
    /* guard exception setup at 0xfffffe000ac5e250. */
    .thread_mach_exc_os_reason = 0x3c8,
    .thread_mach_exc_code = 0x3d0,
    .thread_ast = 0x444,

    /* get_thread_ro / thread_set_exception_ports. */
    .thread_ro_owner = 0x0,
    .thread_ro_task = 0x28,
    .thread_ro_exc_actions = 0x30,

    .arm_kernel_saved_state_sp = 0x60,

    .ipc_space_table = 0x48,
    .ipc_entry_object = 0x0,
    .ipc_entry_size = 0x18,
    /* convert_port_to_thread at 0xfffffe000ac060bc. */
    .ipc_port_kobject = 0x50,
};

/*
 * The iPhone19,2 / 24A446 kernel has the same arm64e.x1 structure layout as
 * iPhone19,4 / 24A94425.  The corresponding code sites are instruction-for-
 * instruction matches at a -0x4000 VM shift. Only `allproc` and the PID hash
 * descriptor move.
 * Keep this as a separate exact target so neither tuple can silently accept a
 * future build.
 */
typedef enum {
    KRWDuoRemoteCallTargetUnsupported = 0,
    KRWDuoRemoteCallTarget24A94425,
    KRWDuoRemoteCallTarget24A446,
    KRWDuoRemoteCallTarget24A5390f,
} KRWDuoRemoteCallTarget;

static inline int KRWDuoSystemValueEquals(const char *name,
                                          const char *expected)
{
    char value[64] = {0};
    size_t size = sizeof(value);
    if (sysctlbyname(name, value, &size, NULL, 0) != 0 || size == 0 ||
        size > sizeof(value)) {
        return 0;
    }
    value[sizeof(value) - 1] = '\0';
    return strcmp(value, expected) == 0;
}

static inline KRWDuoRemoteCallTarget KRWDuoRemoteCallCurrentTarget(void)
{
    static dispatch_once_t once;
    static KRWDuoRemoteCallTarget target;
    dispatch_once(&once, ^{
        if (KRWDuoSystemValueEquals("hw.machine", "iPhone19,4") &&
            KRWDuoSystemValueEquals("kern.osversion", "24A94425")) {
            target = KRWDuoRemoteCallTarget24A94425;
        } else if (KRWDuoSystemValueEquals("hw.machine", "iPhone19,2") &&
                   KRWDuoSystemValueEquals("kern.osversion", "24A446")) {
            target = KRWDuoRemoteCallTarget24A446;
        } else if (KRWDuoSystemValueEquals("hw.machine", "iPhone13,2") &&
                   KRWDuoSystemValueEquals("kern.osversion", "24A5390f")) {
            target = KRWDuoRemoteCallTarget24A5390f;
        } else {
            target = KRWDuoRemoteCallTargetUnsupported;
        }
    });
    return target;
}

/*
 * iPhone13,2 (A14 / T8101), iOS 27.0 beta 24A5390f.
 *
 * A14 is NOT the iPhone19,x "x1" layout, so this is a genuinely separate
 * target rather than a VM shift of the 24A94425 table. The Terminus core
 * resolver derives the krw carrier for A14 (redirect H13) with no profile;
 * only this SpringBoard RemoteCall offset table remains build-specific.
 *
 * This target is DISABLED (returns NULL -> RemoteCall is skipped) until the
 * table is completed from the exact 24A5390f kernelcache in IDA AND confirmed
 * live on device. Fields marked STABLE are consistent across the 24B156 /
 * 24A94425 / 24A446 XNU-27 kernels and the Terminus core resolver; fields set
 * to 0 are build/microarchitecture specific and MUST be derived. Note
 * task_exc_guard already moved 0x5ec (24B156) -> 0x614 (24A94425): nothing
 * here may be assumed. Parenthesized values are the 24A94425 reading, given
 * only as a starting point for the IDA derivation, never to be shipped unread.
 *
 * To enable after filling and verifying every field:
 *   build with -DKRW_A14_24A5390F_VERIFIED=1
 */
#ifndef KRW_A14_24A5390F_VERIFIED
#define KRW_A14_24A5390F_VERIFIED 0
#endif

#if KRW_A14_24A5390F_VERIFIED
static const KRWDuoRemoteCallOffsets kKRWDuoRemoteCallOffsets24A5390f = {
    .allproc = 0x0,                      /* TODO derive live (le_prev walk) */
    .pid_hash_descriptor = 0xfffffff00ad864f8, /* IDA: pfind packs
                                          (desc|0xFF000000000000)+8*(hash &
                                          (~0>>byte6(desc))) */

    .proc_list_next = 0x0,               /* STABLE */
    .proc_pid = 0x60,                    /* IDA: pid == *(p_hash - 0x40) */
    .proc_name = 0x0,                    /* TODO verify (24A94425: 0x56d) */
    .proc_task = 0x768,                  /* STABLE (proc struct size) */
    .proc_pid_hash_link = 0xa0,          /* IDA: p_hash at proc+0xa0 */

    .task_threads = 0x50,                /* STABLE */
    .task_itk_space = 0x310,             /* STABLE */
    .task_exc_guard = 0x0,               /* TODO derive (varies per build) */
    .task_shared_region_slide = 0x0,     /* TODO derive */

    .thread_task_threads = 0x0,          /* TODO derive (24A94425: 0x418) */
    .thread_t_tro = 0x0,                 /* TODO derive (24A94425: 0x428) */
    .thread_options = 0x0,               /* TODO derive (24A94425: 0xc8) */
    .thread_machine_flags = 0x100,       /* STABLE (24B156 & 24A94425) */
    .thread_machine_kstackptr = 0x150,   /* STABLE (24B156 & 24A94425) */
    .thread_rop_pid = 0x0,               /* TODO derive (24A94425: 0x1d0) */
    .thread_jop_pid = 0x0,               /* TODO derive (24A94425: 0x1d8) */
    .thread_mutex_lck_mtx_data = 0x0,    /* TODO derive (24A94425: 0x450) */
    .thread_ctid = 0x0,                  /* TODO derive (24A94425: 0x500) */
    .thread_mach_exc_os_reason = 0x0,    /* TODO derive (24A94425: 0x3c8) */
    .thread_mach_exc_code = 0x0,         /* TODO derive (24A94425: 0x3d0) */
    .thread_ast = 0x0,                   /* TODO derive (24A94425: 0x444) */

    .thread_ro_owner = 0x0,              /* TODO verify (24A94425: 0x0) */
    .thread_ro_task = 0x0,               /* TODO verify (24A94425: 0x28) */
    .thread_ro_exc_actions = 0x0,        /* TODO verify (24A94425: 0x30) */

    .arm_kernel_saved_state_sp = 0x60,   /* STABLE */

    .ipc_space_table = 0x48,             /* STABLE */
    .ipc_entry_object = 0x0,             /* STABLE */
    .ipc_entry_size = 0x18,              /* STABLE */
    .ipc_port_kobject = 0x50,            /* STABLE */
};
#endif

static inline const KRWDuoRemoteCallOffsets *
KRWDuoRemoteCallOffsetsForCurrentTarget(void)
{
    KRWDuoRemoteCallTarget target = KRWDuoRemoteCallCurrentTarget();
    if (target == KRWDuoRemoteCallTarget24A5390f) {
#if KRW_A14_24A5390F_VERIFIED
        return &kKRWDuoRemoteCallOffsets24A5390f;
#else
        return NULL;   /* fail closed until verified on device */
#endif
    }
    if (target == KRWDuoRemoteCallTarget24A94425) {
        return &kKRWDuoRemoteCallOffsets24A94425;
    }
    if (target == KRWDuoRemoteCallTarget24A446) {
        static dispatch_once_t once;
        static KRWDuoRemoteCallOffsets offsets;
        dispatch_once(&once, ^{
            offsets = kKRWDuoRemoteCallOffsets24A94425;
            offsets.allproc = UINT64_C(0xfffffe000b7c8840);
            offsets.pid_hash_descriptor = UINT64_C(0xfffffe000b87f948);
        });
        return &offsets;
    }
    return NULL;
}

/* Existing call sites use both address-of and direct-member forms. */
#define kKRWDuoRemoteCallOffsetsCurrent \
    (*KRWDuoRemoteCallOffsetsForCurrentTarget())

#endif
