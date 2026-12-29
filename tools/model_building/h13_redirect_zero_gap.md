# H13 redirect-zero carrier gap (A14 / iPhone13,x)

## Status

iPhone13,2 / 24A5390f (A14, T8101) reaches `krw_init` READY: the resolver
derives the exact-kernelcache layout, KASLR, ANE subtype 4, template identity,
ANE transport and carrier selection all succeed. **The first real kernel read
then fails inside the ANE carrier**, so the read/write primitive is not yet
functional on A14.

Observed on device:

```
KRW ready: slide=0x2ae04000 base=0xfffffff031e10000
KRW error -4: ... zero64 did not reach the pinned post-store failure:
  loaded=0 handle=0 error=com.apple.appleneuralengine:6 ... Program load
  failure (0x10004)
```

## Root cause

`KRWTargetConfigure` selects, for ANE subtype 4 in **redirect** geometry
(`sources/krw/target.m` case 4): native read `read_h13_template` +
`transientZeroWrite` with `zeroMapCount = 2` and the redirect zero
`zero_h18_template`.

The read primitive issues a transient `zero64` (`sources/krw/krw_ane_write.m`),
which deliberately drives the ANE program load to a controlled
"pinned post-store" failure. `expectedFailResult` accepts only ANE error
`code 53 or 59`, `_ANEErrorUnderlyingStatus == 1`, `_ANEErrorLoadStage == 4`.

On A14 the ANE instead returns `code 6` / underlying `0x10004`
("Program load failure") at an earlier stage, so the controlled failure is
never reached and the read aborts.

Why: the zero model is the wrong ANE **generation**.

| template (`resources/*.hwx`) | header subtype (off 8) | generation |
|---|---|---|
| `read_h13_template.hwx`  | 0x04 | H13 (H11-gen) — loads on A14 |
| `zero_h12_template.hwx`  | 0x03 | H12 (H11-gen) — legacy, 1-map |
| `zero_h18_template.hwx`  | 0x0b | **H18/H19-gen** — redirect, 2-map |

A14's ANE is H11-generation (`com.apple.driver.AppleH11ANEInterface`). The only
2-map **redirect** zero in the tree, `zero_h18_template`, is compiled for the
H18 generation (its seed, `h18_zero_seed.mil`, is `func main<ios18>` and
`build_h18_zero_template.cpp` requires seed header subtype 11). Patching the
on-disk subtype byte to 4 at load time (`-templateNamed:`) does not change the
compiled model body, so H11 firmware rejects it.

There is **no H11-generation redirect (2-map) zero template** in the tree. H13
is the first H11-generation device with redirect carrier geometry, so this
combination has never been runtime-validated (there is no `iphone13,x`
device profile).

## What is needed

Build an H11-generation redirect zero HWX (`zero_h13_template.hwx`, 2-map),
then wire it in `target.m` case 4 (and likely cases 5/6 for H11-gen redirect)
in place of `zero_h18_template`:

1. Compile a zero seed MIL for the H11/H13 ANE opset (not `<ios18>`) into an
   HWX seed, the H13 analogue of `h18_zero_seed.mil`. The working
   `read_h13_template.hwx` is the reference for the H11-gen redirect model
   format that A14 firmware accepts.
2. Re-derive the byte offsets / relocation layout in a
   `build_h13_zero_template.cpp` (the H18 builder's offsets — 0x14000 size,
   relocation file 0x2268, etc. — are specific to the H18 seed and will differ).
3. Validate on an A14 device: the `zero64` must reach the pinned post-store
   failure (`expectedFailResult`: ANE code 53/59, underlying 1, stage 4).
   Iterate the model/relocations until it does.

This requires the macOS ANE/CoreML model-compiler toolchain and on-device
iteration; it cannot be produced or validated on a Windows host without the
device.

## Not blocked on this

The core resolver, KASLR, exact-kernelcache target derivation, ANE subtype
recognition, template identity, ANE transport and carrier selection are all
confirmed working on A14 / 24A5390f. The demo's SpringBoard RemoteCall offset
table and its read-only offset probe (`krw_duo_dump_a14_offsets`) are ready to
run the moment the H13 read primitive works, since both only need `krw`
reads.
