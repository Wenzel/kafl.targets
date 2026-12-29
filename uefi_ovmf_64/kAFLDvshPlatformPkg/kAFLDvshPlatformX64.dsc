## @file
#  OVMF X64 with SMM, the Damn Vulnerable SMI Handler (DVSH) and its kAFL harness.
#
#  Build with -D SMM_REQUIRE=TRUE (see `run.sh dvsh`). SMM protections:
#    -D DVSH_PT_PROTECT=TRUE   SMM page-table protection (PcdCpuSmmRestrictedMemoryAccess)
#    -D DVSH_HEAP_GUARD=TRUE   SMM page and pool guard (PcdHeapGuardPropertyMask BIT2|BIT3)
#  With -t CLANGSAN on an edk2 that carries FuzzUEr's sanitizer, every SMM module
#  gets ASan and UBSan.
#
#  SPDX-License-Identifier: BSD-2-Clause-Patent
##

[Defines]
  !include OvmfPkg/OvmfPkgX64.dsc

[Defines]
  PLATFORM_NAME                  = kAFLDvsh
  PLATFORM_GUID                  = 0805D823-1613-475F-A231-1B2DFB9C430B
  OUTPUT_DIRECTORY               = Build/kAFLDvsh
  DEFINE KAFL_DXE_FDF_INC        = kAFLDvshPlatformPkg/kAFLDvsh.fdf.inc

  DEFINE DVSH_PT_PROTECT         = FALSE
  DEFINE DVSH_HEAP_GUARD         = FALSE

  # DVSH is full of deliberate bugs; keep GCC from rejecting them (-Werror) at build time.
  DEFINE DVSH_WARN_FLAGS         = -Wno-error=dangling-pointer -Wno-error=use-after-free -Wno-error=free-nonheap-object -Wno-error=stringop-overflow -Wno-error=array-bounds -Wno-error=maybe-uninitialized -Wno-error=uninitialized -Wno-error=return-local-addr -Wno-error=div-by-zero -Wno-error=shift-count-overflow -Wno-error=nonnull -Wno-error=unused-but-set-variable

[Components.X64]
  DamnVulnerableSmmPkg/DvshSmi/DvshSmi.inf {
    <BuildOptions>
      GCC:*_*_*_CC_FLAGS = $(DVSH_WARN_FLAGS)
!if $(TOOL_CHAIN_TAG) == "CLANGSAN"
      # Unlike the other SMM modules, keep the stack redzones (no -asan-stack=0)
      *_CLANGSAN_X64_SAN_FLAGS == $(ASAN_SAN_FLAGS) $(DVSH_NO_UBSAN_HANDLERS)
!endif
  }
  DamnVulnerableSmmPkg/DvshHarness/DvshHarness.inf {
!if $(TOOL_CHAIN_TAG) == "CLANGSAN"
    <BuildOptions>
      GCC:*_*_*_CC_FLAGS = -D DVSH_ASAN
    <LibraryClasses>
      NULL|MdeModulePkg/Library/AsanLib/AsanLib.inf
!endif
  }

# The two protections are mutually exclusive on X64 (see PcdCpuSmmRestrictedMemoryAccess in UefiCpuPkg.dec).
[PcdsFixedAtBuild.X64]
  gUefiCpuPkgTokenSpaceGuid.PcdCpuSmmRestrictedMemoryAccess|$(DVSH_PT_PROTECT)
!if $(DVSH_HEAP_GUARD) == TRUE
  # SMM pool and page allocations are EfiRuntimeServicesData (BIT6)
  gEfiMdeModulePkgTokenSpaceGuid.PcdHeapGuardPropertyMask|0x0C
  gEfiMdeModulePkgTokenSpaceGuid.PcdHeapGuardPoolType|0x40
  gEfiMdeModulePkgTokenSpaceGuid.PcdHeapGuardPageType|0x40
!endif
