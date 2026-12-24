#!/bin/bash
#
# kAFL helper script to build and launch UEFI components
#
# Copyright 2019-2020 Intel Corporation
# SPDX-License-Identifier: MIT
#

set -e

EDK2_REPO="https://github.com/tianocore/edk2.git"
EDK2_TAG="edk2-stable202611"

function usage() {
  cat >&2 << HERE

Build and fuzz the UEFI OVMF sample.

This script assumes KAFL at $KAFL_ROOT and EDK2 cloned to $EDK2_ROOT.
Build settings in Conf/target.txt will be overridden with '$BUILD_OPTS'.

Usage: $0 <target>

Targets:
  fuzz           - fuzz sample agent in kAFL
  noise <file>   - process <file> in trace mode to collect coverage info
  cov <dir>      - process <dir> in trace mode to collect coverage info
  edk2           - download edk2 $EDK2_TAG + build deps
  dxe_null       - build kAFL Dxe NULL Fuzzing platform
  ovmf           - Build genuine OVMF platform, for post DXE fuzzing
  app            - Build application the harness

Damn Vulnerable SMI Handler (DVSH), <step> selects the SMM protections:
  1 none, 2 PcdCpuSmmRestrictedMemoryAccess, 3 SMM heap guard, 4 both

  dvsh <step>          - build OVMF+SMM with DVSH and its harness into dvsh/step<step>/
  dvsh_replay <step>   - run one crafted seed per DVSH bug in kAFL, print the verdicts
  dvsh_fuzz <step>     - fuzz DVSH in kAFL (extra arguments go to kafl fuzz)
HERE
  exit
}

function fail {
  echo -e "\nError: $@\n" >&2
  exit 1
}

function install_edk2()
{
  # needs nasm, iasl, uuid-dev and g++-multilib: see the Dockerfile at the repository root
  # download + apply patch unless install folder already exists
  if [ -d $EDK2_ROOT ]; then
    [ "$(git -C $EDK2_ROOT describe --tags --exact-match 2>/dev/null)" = "$EDK2_TAG" ] ||
      fail "$EDK2_ROOT is not $EDK2_TAG, remove it to download $EDK2_TAG"
    echo "[*] Folder exists, assume it is already patched.."
    pushd $EDK2_ROOT
  else
    git clone --branch "$EDK2_TAG" "$EDK2_REPO" "$EDK2_ROOT"
    pushd "$EDK2_ROOT"
    # subhook is a dead upstream repository, only edk2's own unit tests use it
    git submodule update --init --depth 1 $(git config -f .gitmodules --get-regexp path | awk '{print $2}' | grep -v SubhookLib)
    # CpuDeadLoop()/CpuBreakpoint() issue kAFL hypercalls (edk2_kafl.patch)
    ln -s ../../../../nyx_api.h MdePkg/Include/nyx_api.h
    git apply $SCRIPT_ROOT/edk2_kafl.patch $SCRIPT_ROOT/edk2_kafl_ovmf.patch || exit
  fi
  make -C BaseTools -j $(nproc)
  export EDK_TOOLS_PATH=$PWD/BaseTools
  . edksetup.sh BaseTools
  popd
}

function build_ovmf()
{
  [ -d $EDK2_ROOT/BaseTools ] || fail "Please set correct \$EDK2_ROOT"
  pushd $EDK2_ROOT
  export EDK_TOOLS_PATH=$PWD/BaseTools
  . edksetup.sh BaseTools

  which build || fail "Could not find 'build' util. Abort."

  build $BUILD_OPTS $SHELL_OPTS -p OvmfPkg/OvmfPkg${OVMF_DSC_ARCH}.dsc

  echo "Build done, copy target files.."
  cp -v Build/Ovmf${ARCH}/${BUILD}_${TOOL}/FV/OVMF.fd $TARGET_BIN
  cp -v Build/Ovmf${ARCH}/${BUILD}_${TOOL}/FV/OVMF_CODE.fd $SCRIPT_ROOT
  cp -v Build/Ovmf${ARCH}/${BUILD}_${TOOL}/FV/OVMF_VARS.fd $SCRIPT_ROOT
  popd
}

function build_platform()
{
  echo
  echo Building package $1, output platform name $2, extra build opts $3
  echo
  sleep 1

  [ -d $EDK2_ROOT/BaseTools ] || fail "Please set correct \$EDK2_ROOT"
  pushd $EDK2_ROOT
  export PACKAGES_PATH=$SCRIPT_ROOT
  export EDK_TOOLS_PATH=$PWD/BaseTools
  . edksetup.sh BaseTools

  which build || fail "Could not find 'build' util. Abort."

  # Already built with my OVMF platform
  # @see in kAFLDxeHarnessPkg/App/kAFLApp.inf
  build $BUILD_OPTS $SHELL_OPTS $3 -p "$1/kAFLDxePlatform${OVMF_DSC_ARCH}.dsc"

  echo "Build done, copy target files.."
  # Copy new platform
  cp -v "Build/$2/${BUILD}_${TOOL}/FV/OVMF.fd" $TARGET_BIN
  cp -v "Build/$2/${BUILD}_${TOOL}/FV/OVMF_CODE.fd" $SCRIPT_ROOT
  cp -v "Build/$2/${BUILD}_${TOOL}/FV/OVMF_VARS.fd" $SCRIPT_ROOT

  # Copy harness
  cp -v "Build/$2/${BUILD}_${TOOL}/X64/kAFLApp.efi" $SCRIPT_ROOT/fake_hda/harness.efi

  popd
}

function build_null()
{
  EXTRA=""
  build_platform kAFLDxePlatformNullPkg kAFLNull "$EXTRA"
}

function build_dvsh()
{
  local pt=FALSE hg=FALSE
  case "$1" in
    1) ;;
    2) pt=TRUE ;;
    3) hg=TRUE ;;
    4) pt=TRUE; hg=TRUE ;;
    *) usage ;;
  esac
  test $ARCH = "X64" || fail "DVSH is built for ARCH=X64 only"

  [ -d $EDK2_ROOT/BaseTools ] || fail "Please set correct \$EDK2_ROOT"
  pushd $EDK2_ROOT
  export PACKAGES_PATH=$SCRIPT_ROOT
  export EDK_TOOLS_PATH=$PWD/BaseTools
  . edksetup.sh BaseTools

  which build || fail "Could not find 'build' util. Abort."

  build $BUILD_OPTS -p kAFLDvshPlatformPkg/kAFLDvshPlatformX64.dsc \
    -D SMM_REQUIRE=TRUE -D DEBUG_ON_SERIAL_PORT \
    -D DVSH_PT_PROTECT=$pt -D DVSH_HEAP_GUARD=$hg

  echo "Build done, copy target files.."
  local out=$DVSH_ROOT/step$1
  mkdir -p $out
  cp -v Build/kAFLDvsh/${BUILD}_${TOOL}/FV/OVMF_CODE.fd $out
  cp -v Build/kAFLDvsh/${BUILD}_${TOOL}/FV/OVMF_VARS.fd $out
  cp -v Build/kAFLDvsh/${BUILD}_${TOOL}/X64/DamnVulnerableSmmPkg/DvshSmi/DvshSmi/DEBUG/DvshSmi.debug $out
  popd
}

function build_app()
{
  [ -d $EDK2_ROOT/BaseTools ] || ( echo "Please set correct EDK2_ROOT"; exit )
  pushd $EDK2_ROOT
  export PACKAGES_PATH=$SCRIPT_ROOT
  export EDK_TOOLS_PATH=$PWD/BaseTools
  . edksetup.sh BaseTools

  which build || exit

  build $BUILD_OPTS -p ${APP}Pkg/$APP.dsc

  echo "Build done, copy target files.."
  # XXX Should distinguish OVMF target architecture from harness architecture
  cp -v Build/${APP}Pkg/${BUILD}_${TOOL}/X64/$APP.efi $SCRIPT_ROOT/fake_hda/harness.efi
  popd
}

function fuzz()
{
  # Note: -ip0 depends on your UEFI build and provided machine memory!
  # To debug qemu, append -D -d to qemu extra and you'll have qemu logs
  kafl fuzz --purge \
    --bios $TARGET_BIN \
    $TARGET_RANGE \
    --qemu-extra="-hda fat:rw:$SCRIPT_ROOT/fake_hda" \
    --work-dir /dev/shm/kafl_uefi \
    $KAFL_OPTS $*
}

# q35 (SMM), firmware on secure pflash, on the qemu-libafl-bridge QEMU: each
# worker boots to its own root snapshot, the variable store is never written back.
function dvsh_kafl()
{
  local cmd=$1 step=$2; shift 2
  local img=$DVSH_ROOT/step$step
  test -f $img/OVMF_CODE.fd || fail "No $img/OVMF_CODE.fd, run '$0 dvsh $step' first"
  test -x $DVSH_QEMU || fail "No qemu-libafl-bridge build at $DVSH_QEMU"
  kafl $cmd \
    --qemu-path=$DVSH_QEMU \
    --qemu-base="$DVSH_QEMU_BASE" \
    --qemu-extra="-drive if=pflash,format=raw,unit=0,readonly=on,file=$img/OVMF_CODE.fd -drive if=pflash,format=raw,unit=1,snapshot=on,file=$img/OVMF_VARS.fd" \
    $DVSH_RANGE "$@"
}

function dvsh_fuzz()
{
  local step=$1; shift
  # The bridge's nyx device has no Redqueen. An SMI can outlast the 1 ms soft
  # timeout under load: --t-check confirms each timeout against the hard one.
  dvsh_kafl fuzz $step --purge --work-dir /dev/shm/kafl_dvsh_step$step -p 8 --t-check "$@"
}

function dvsh_replay()
{
  local step=$1
  local img=$DVSH_ROOT/step$step
  local work=/dev/shm/kafl_dvsh_step$step
  local seeds=$DVSH_ROOT/seeds-step$step

  # Boot once: takes the snapshot and logs where SMM loaded DvshSmi
  dvsh_kafl debug $step --action single --purge --work-dir $work --input /dev/null > /dev/null 2>&1 || true
  grep -q "DVSH harness: CommBuffer" $work/serial_1337.log ||
    fail "step $step never reached the harness, see $work/serial_1337.log"
  rm -rf $seeds
  python3 $SCRIPT_ROOT/dvsh_gen_seeds.py $seeds --boot-log $work/serial_1337.log --symbols $img/DvshSmi.debug

  local seed reason caught=0 total=0
  for seed in $seeds/*; do
    reason=$(dvsh_kafl debug $step --action single --resume --work-dir $work --input $seed 2>&1 | sed -n 's/^Exit reason: //p')
    printf "%-42s %s\n" "$(basename $seed)" "${reason:-error}"
    total=$((total + 1))
    [ "$reason" = "regular" ] || caught=$((caught + 1))
  done
  echo "$caught of $total caught"
}

function noise()
{
  pushd $KAFL_ROOT/fuzzer
  TEMPDIR=$(mktemp -d -p /dev/shm)
  WORKDIR=$1; shift
  echo
  echo "Using temp workdir >>$TEMPDIR<<.."
  echo
  sleep 1

  # Note: VM configuration and trace settings should match those used during fuzzing
  kafl debug --action noise --purge \
    --bios $TARGET_BIN \
    $TARGET_RANGE \
    --qemu-extra="-hda fat:rw:$SCRIPT_ROOT/fake_hda" \
    --work-dir $TEMPDIR \
    --input $WORKDIR $*
  popd
}

function cov()
{
  WORKDIR=$1
  echo
  echo "Using temp workdir >>$TEMPDIR<<.."
  echo
  sleep 1

  # Note: VM configuration and trace settings should match those used during fuzzing
  kafl cov --resume \
    --bios $TARGET_BIN \
    $TARGET_RANGE \
    --qemu-extra="-hda fat:rw:$SCRIPT_ROOT/fake_hda" \
    --work-dir $WORKDIR \
    --input $WORKDIR
  popd
}


##
## Main
##

# disable possibly pre-configured edk2 workspace
unset EDK_TOOLS_PATH
unset WORKSPACE
unset CONF_PATH
unset PACKAGES_PATH

# edk2 overrides the kAFL WORKSPACE so we base everything in SCRIPT_ROOT
SCRIPT_ROOT="$(cd `dirname $0` && pwd)"
EDK2_ROOT=$SCRIPT_ROOT/edk2.git

##
## Fuzzer / Target Configuration
##

export KAFL_CONFIG_FILE="$SCRIPT_ROOT/kafl.yaml"
KAFL_OPTS="--redqueen --grimoire -p 8"
TARGET_BIN=$SCRIPT_ROOT/bios.bin
TARGET_RANGE="-ip0 0x2000000-0x2F00000 -ip1 0xF000000-0xFF00000"

DVSH_ROOT=$SCRIPT_ROOT/dvsh
# QEMU-Nyx 4.2 on a stock kernel (perf PT, VMware backdoor) injects a #DB at the
# first NEXT_PAYLOAD after its root snapshot; the bridge does not.
DVSH_QEMU=${DVSH_QEMU:-$KAFL_ROOT/qemu-bridge/build/qemu-system-x86_64}
# The model-id tail is what nyx_api.h reads to pick the VMware backdoor
DVSH_QEMU_BASE="-accel kvm -machine q35,smm=on,vmport=off -cpu Haswell-noTSX,-rdrand,stepping=4,model-id=\"Intel Core (Haswell)            NYX vCPU (NO-PT)\" -no-reboot -net none -display none -global driver=cfi.pflash01,property=secure,value=on"
# SMRAM: the 16 MB extended TSEG QEMU offers at the top of the 256 MB of guest RAM
DVSH_RANGE="-ip0 0xF000000-0x10000000"

#BUILD=RELEASE
BUILD=DEBUG
#BUILD=NOOPT

# Architecture selection
#ARCH=IA32
ARCH=X64
#ARCH=3264
TOOL=GCC

APP=TestBMP
APP=TestDecompress

BUILD_OPTS=""
OVMF_DSC_ARCH=""

if test $ARCH = "X64"
then
  BUILD_OPTS="-a X64"
  OVMF_DSC_ARCH="X64"
elif test $ARCH = "3264"
then
  BUILD_OPTS="-a IA32 -a X64"
  OVMF_DSC_ARCH="Ia32X64"
else
  fail "Bad target architecture configuration"
fi

BUILD_OPTS="${BUILD_OPTS} \
    -t ${TOOL} \
    -b ${BUILD} \
    -n $(nproc)"

# boot the EFI shell's startup.nsh without the 5 s countdown
SHELL_OPTS="--pcd gEfiShellPkgTokenSpaceGuid.PcdShellDefaultDelay=0"


CMD=$1; shift || usage

case $CMD in
  "fuzz")
    fuzz $*
    ;;
  "noise")
    test -f "$1" || usage
    noise $*
    ;;
  "cov")
    test -d "$1" || usage
    cov $1
    ;;
  "edk2")
    install_edk2
    ;;
  "dxe_null")
    build_null
    ;;
  "ovmf")
    build_ovmf
    ;;
  "app")
    build_app
    ;;
  "dvsh")
    build_dvsh $1
    ;;
  "dvsh_replay")
    test -n "$1" || usage
    dvsh_replay $1
    ;;
  "dvsh_fuzz")
    test -n "$1" || usage
    dvsh_fuzz "$@"
    ;;
  *)
    usage
    ;;
esac
