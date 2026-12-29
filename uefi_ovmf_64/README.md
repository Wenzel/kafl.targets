# kAFL Setup for Fuzzing UEFI / OVMF

Example setup for fuzzing UEFI libraries or applications in kAFL.

The harness is build as an .efi application that is launched from EFI shell.
Other setups are possible, for example embedding the kAFL agent into early boot
OVMF modules to fuzz them more directly. It should also be possible to fuzz SMM
handlers using Qemu/KVM.

## Getting Started

Essentially you need to download and install EDK2. The harness is realized as
out-of-tree EFI applications. Qemu then offers an easy option to launch your
custom BIOS.

Below are further notes for manual setup/debug. Most of this is automated in `compile.sh`:

```
$ ./targets/uefi_ovmf_64/compile.sh edk2 # activate EDKII toolchain, download if not available
$ ./targets/uefi_ovmf_64/compile.sh ovmf # build OVMF
$ ./targets/uefi_ovmf_64/compile.sh app  # build kAFL sample
$ ./targets/uefi_ovmf_64/compile.sh run  # launch sample in kAFL
```

**Note:**
- kAFL requires an -ip0 parameter to indicate the address range of the target
  code inside the guest. The relevant load address of the .efi app can be
  extracted from the UEFI boot log (build OVMF with `-DDEBUG_ON_SERIAL_PORT`).
- To get you started, the helper script uses a very large (invalid) range
  leading to potential non-determinisim in the coverage feedback. The sample
  harnesses also print the address of the target function to the console.
- The custom OVMF or Qemu build appears to be sensitive to the overall memory
  given to the guest (-m). In case of erros, use below steps to validate that
  your OVMF build and app actually starts as expected.


## Tiano/EDK2 Setup

You need Tianocore EDKII to build OVMF, which basically UEFI for Qemu. Also depends on openssl.
If the `compile.sh` helper does not work for you, here are the basic steps:

- Basics:  https://github.com/tianocore/tianocore.github.io/wiki/Common-instructions
- OVMF:    https://github.com/tianocore/tianocore.github.io/wiki/How-to-build-OVMF
- OpenSSL: https://github.com/tianocore/edk2/blob/master/CryptoPkg/Library/OpensslLib/OpenSSL-HOWTO.txt

It typically boils down to this:

```
$ git clone https://github.com/tianocore/edk2 edk2.git
$ cd edk2.git
$ git checkout -b edk2-stable201905
$ git submodule update --init --recursive
$ make -C BaseTools
$ export EDK_TOOLS_PATH=$PWD/BaseTools
$ . edksetup.sh BaseTools
```

Set your build options in Conf/target.txt:

```
ACTIVE_PLATFORM       = OvmfPkg/OvmfPkgX64.dsc
TARGET_ARCH           = X64
TOOL_CHAIN_TAG        = GCC5
TARGET                = DEBUG
```

Try to build the OVMF package. In case of problems, check the wiki pages for help:

```
$ build
$ ls -l Build/OvmfX64/RELEASE_GCC5/FV/*.fd
$ cp Build/OvmfX64/RELEASE_GCC5/FV/OVMF.fd ~/kafl/bios.bin
```

## Debugging Qemu Startup

Qemu has multiple options to load PC firmware. You may find one to work better than others:
```
 -L:      qemu-system-x86_64 -L .
 -pflash: qemu-system-x86_64 -pflash bios.bin
 -bios:   qemu-system-x86_64 --bios bios.bin
```

Make sure that your bios.bin actually works (1) in KVM mode (2) with the same
Qemu version (3) with the patched/custom qemu build used by kAFL. Debug this
step first if it does not work and determine the required parameters/patches.
Compare against the command line used by kAFL (see debug.log).

This should get your bios.bin booted and land you into EFI shell:

```
$ ./qemu-4.0.0/x86_64-softmmu/qemu-system-x86_64 -enable-kvm --pflash bios.bin -net none -serial mon:stdio
```

Build an EFI app and test if it is presented and loaded properly in the VM:

```
$ ./targets/uefi_ovmf_64/compile.sh app
$ FAKE_HDA=$PWD/targets/uefi_ovmf_64/fake_hda
$ qemu-system-x86_64 -pflash bios.bin -hda fat:rw:$FAKE_HDA -net none -serial mon:stdio
```

## Damn Vulnerable SMI Handler (DVSH)

`DamnVulnerableSmmPkg` is an SMI handler with 50 intentional bugs, built into
OVMF with SMM (q35) next to `DvshHarness`, a DXE driver that hands each kAFL
payload to the handler through `EFI_SMM_COMMUNICATION_PROTOCOL` once the SMM
protections are locked. `edk2_kafl.patch` turns `CpuDeadLoop()` and
`CpuBreakpoint()` into kAFL panics, so an EDK2 `ASSERT` or a fatal exception is
a crash at once instead of a timeout.

A step selects the SMM protections:

| Step | `PcdCpuSmmRestrictedMemoryAccess` | SMM Heap Guard | ASan + UBSan |
|:-:|:-:|:-:|:-:|
| 1 | | | |
| 2 | ✓ | | |
| 3 | | ✓ | |
| 4 | ✓ | ✓ | |
| 5 | ✓ | | ✓ |

```
$ ./run.sh edk2
$ ./run.sh dvsh 2          # build into dvsh/step2/
$ ./run.sh dvsh_replay 2   # one crafted seed per bug, prints each verdict
$ ./run.sh dvsh_fuzz 2     # coverage-guided fuzzing of SMRAM
```

The `dvsh_*` commands run kAFL's configured QEMU (`qemu_path`, or
`$KAFL_QEMU_PATH`) on a q35 machine with SMM; `$DVSH_QEMU_BASE` replaces the
QEMU base arguments, e.g. for a QEMU without the `kAFL64-Hypervisor` CPU models.
Seeds caught by `dvsh_replay`, all other seeds survive every step:

| Seed | 1 | 2 | 3 | 4 | 5 |
|---|:-:|:-:|:-:|:-:|:-:|
| smm-callout, corrupted-function-pointer, double-free | ✓ | ✓ | ✓ | ✓ | ✓ |
| the 12 `*-oob-*-huge` seeds (non-canonical address) | ✓ | ✓ | ✓ | ✓ | ✓ |
| raw-read-mem, raw-write-mem | | ✓ | | ✓ | ✓ |
| heap-oob-read/write-overflow-1byte | | | ✓ | ✓ | ✓ |
| heap-oob-read/write-underflow-1byte | | | | | ✓ |
| the 4 `stack-oob-*-1byte` and 4 `global-oob-*-1byte` seeds | | | | | ✓ |
| use-after-free | | | | | ✓ |
| signed-int-overflow, int-underflow, shift-oob, array-index-oob, divide-by-zero, stack-canary-smash, unreachable, vla-bound | | | | | ✓ |
| **Caught** | **15** | **17** | **17** | **19** | **38** |

null-deref survives steps 2, 4 and 5: since edk2 `aeb9d83e03`, OVMF leaves page 0
out of the memory map, and restricted memory access only unmaps what is in it.

### Step 5: AddressSanitizer in SMM

Step 5 uses the experimental ASan port of
[FuzzUEr](https://github.com/BreakingBoot/FuzzUEr). `./run.sh edk2` clones edk2 a
second time into `edk2-asan.git` and runs FuzzUEr's `apply_asan.py` on it: the port
changes OVMF for every build, so steps 1-4 and the other targets keep the plain
tree. Pinned commits (see `run.sh`):

| Repository | Commit |
|---|---|
| `tianocore/edk2` (master, 2026-12-29) | `87a48a35de` |
| `BreakingBoot/uefi_asan`, the port tool | `15337ac0a4` |
| `cglosner/edk2`, the edk2 fork it takes the port from | `9663d4425c` |

The last two are the submodules of FuzzUEr `a1215c50c`.

- It needs clang and the LLVM tools (`llvm-ar`, `LLVMgold.so`) on top of the GCC
  build's dependencies: `apt install clang llvm`. Tested with Ubuntu's clang 18 and 21,
  FuzzUEr itself uses 15. `$CLANGSAN_BIN` selects another one, with a trailing slash:
  `CLANGSAN_BIN=/usr/lib/llvm-21/bin/ ./run.sh dvsh 5`.
- The compiler instruments the SMM core and every SMM driver, DvshSmi with stack
  redzones too. The SMM page and pool allocators poison what they free. The shadow is
  32 MB of normal RAM at `0x5000000`.
- `PcdCpuSmmRestrictedMemoryAccess` is on as well: ASan does not check whether an
  access leaves SMRAM, the page tables do. raw-read-mem and raw-write-mem are thus a
  page fault (`crash`), not a `kasan`. `edk2_kafl_asan.patch` moves the state AsanLib
  shares between modules from the HOB list, which this protection unmaps from SMM, to
  a reserved page in front of the shadow.
- `edk2_kafl_asan.patch` makes a report a `HYPERCALL_KAFL_KASAN`: kAFL shows it as
  `kasan`, other faults stay `crash`. Reports before the harness starts are only
  printed on the serial port. The patch also turns off two defaults of recent clang
  versions that the runtime does not support.
- kAFL discards the serial output of the fuzzing loop, so the class of a report
  (`bug_descr=...`) is not in `serial_*.log`.
- Instrumented code overflows the Intel PT buffer often, and QEMU-Nyx cannot decode
  every such trace: about a fifth to a quarter of the executions of `dvsh_fuzz 5`
  only have partial coverage.
- Use a QEMU-Nyx with the commit "nyx: keep the result of an execution whose trace
  cannot be decoded". Older ones report a crash with such a trace as `regular`:
  `dvsh_replay 5` missed 5 and 6 of the 38 seeds in two runs, not the same ones.

## References

- https://github.com/shijunjing/edk2/tree/sanitizer

- https://edk2-docs.gitbooks.io/security-advisory/
- https://edk2-docs.gitbooks.io/security-advisory/edk-ii-tianocompress-bounds-checking-issues.html
- https://edk2-docs.gitbooks.io/security-advisory/stack-overflow-on-corrupted-bmp.html
