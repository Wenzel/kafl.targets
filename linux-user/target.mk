# A linux-user/ fuzzing target: the agent kernel, the initrd and kAFL, shared
# by the targets. Build and fuzz in Docker, DOCKER=0 (or no Docker) on the host:
#   make                              kernel, initrd and the target
#   make fuzz                         the same, then kafl $(FUZZ_ARGS)
#   make kafl ARGS="cov --resume --input $KAFL_WORKDIR"
#   make SANITIZERS="kasan ubsan"     kernel sanitizers, see below
#   make clean / distclean            the target / the kernel and initrd too
# The target's Makefile sets, before including this file:
#   TARGET      src/$(TARGET).c, built into sharedir/ for agent.sh to hget
#   FUZZ_ARGS   kafl arguments of "make fuzz"
#   SUBMODULES  its submodules, fetched on first use
# and gives "build" what else it needs, and a "clean". Its kafl.yaml points
# kAFL at the kernel, the initrd and the sharedir.
include $(dir $(lastword $(MAKEFILE_LIST)))Makefile.inc
include $(LINUX_USER_DIR)/../docker.mk

LINUX_AGENT_DIR := $(LINUX_USER_DIR)/linux_kafl_agent
LINUX_AGENT_CONFIG := $(LINUX_AGENT_DIR)/.config
BZIMAGE := $(LINUX_AGENT_DIR)/arch/x86/boot/bzImage
INITRD := $(LINUX_USER_DIR)/scripts/kafl_initrd.cpio.gz
# where gen_initrd.sh takes the kernel modules from
MODULES_DIR := $(LINUX_USER_DIR)/scripts/modules
SUBMODULES += $(LINUX_AGENT_DIR)

# Sanitizers to build the kernel with, each one a fragment in configs/. The
# kernel is shared and the choice is remembered: a plain "make" keeps the last.
#   make SANITIZERS="kasan ubsan"
#   make SANITIZERS=                # back to no sanitizer
SANITIZERS_STAMP := $(LINUX_USER_DIR)/.sanitizers
SANITIZERS ?= $(file <$(SANITIZERS_STAMP))
ifneq ($(strip $(SANITIZERS)),$(strip $(file <$(SANITIZERS_STAMP))))
.PHONY: $(SANITIZERS_STAMP)
endif
CONFIG_FRAGMENTS := $(patsubst %,$(LINUX_USER_DIR)/configs/%.config,base $(SANITIZERS))

# Kernel build jobs: a KASAN build takes about 500 MB per job
JOBS ?= $(shell nproc)

FUZZ_ARGS ?= fuzz --purge

.PHONY: all image build clean distclean fuzz kafl

ifeq ($(DOCKER),1)
# this Makefile again, inside the image. The submodules from here: the image
# does not see the git directory of a worktree.
all: image $(SUBMODULES:=/Makefile)
	$(DOCKER_RUN) kafl-targets make $(MAKEOVERRIDES) DOCKER=0

image:
	$(MAKE) -C $(TARGETS_DIR) image
else
all: $(INITRD) build
endif

build: $(BZIMAGE)

ifdef TARGET
build: sharedir/$(TARGET)

sharedir/$(TARGET): src/$(TARGET).c $(LIBNYX_AGENT)
	$(AGENT_CC)
endif

$(SUBMODULES:=/Makefile):
	git -C $(TARGETS_DIR) submodule update --init --depth 1 $(@D)

$(SANITIZERS_STAMP):
	echo "$(strip $(SANITIZERS))" > $@

# Configure the kernel, again when the sanitizers or a fragment change
$(LINUX_AGENT_CONFIG): $(CONFIG_FRAGMENTS) $(SANITIZERS_STAMP) | $(LINUX_AGENT_DIR)/Makefile
	$(MAKE) -C $(LINUX_AGENT_DIR) x86_64_defconfig
	cd $(LINUX_AGENT_DIR) && ./scripts/kconfig/merge_config.sh .config $(CONFIG_FRAGMENTS)

# Always handed to kbuild, which tracks the kernel sources: what depends on
# the bzImage is rebuilt only when it changed.
$(BZIMAGE): $(LINUX_AGENT_CONFIG) FORCE
	# options new to an updated kernel take their default
	$(MAKE) -C $(LINUX_AGENT_DIR) olddefconfig
	$(MAKE) -C $(LINUX_AGENT_DIR) -j $(JOBS)

# busybox, vmcall, loader.sh and the modules of that kernel. loader.sh gets
# agent.sh from the target's sharedir, and agent.sh everything else.
$(INITRD): $(BZIMAGE) $(VMCALL) $(LINUX_USER_DIR)/scripts/gen_initrd.sh $(wildcard $(LINUX_USER_DIR)/initrd_template/*)
	rm -rf $(MODULES_DIR)
	$(MAKE) -C $(LINUX_AGENT_DIR) modules_install INSTALL_MOD_PATH=$(MODULES_DIR)
	$(GEN_INITRD) $@ $(VMCALL)

distclean: clean
	-$(MAKE) -C $(LINUX_AGENT_DIR) clean
	$(MAKE) -C $(LIBNYX_AGENT_ROOT) clean
	rm -rf $(INITRD) $(MODULES_DIR) $(VMCALL) $(SANITIZERS_STAMP)

fuzz: ARGS ?= $(FUZZ_ARGS)
fuzz: all kafl

# any kafl command on the current build
kafl:
	mkdir -p $(KAFL_WORKDIR)
	$(KAFL) $(ARGS)
