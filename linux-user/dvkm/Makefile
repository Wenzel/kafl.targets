MAKEF_DIR := $(shell dirname $(realpath $(firstword $(MAKEFILE_LIST))))

# Paths
LINUX_USER_DIR := $(realpath $(MAKEF_DIR)/..)
LINUX_AGENT_DIR := $(LINUX_USER_DIR)/linux_kafl_agent
GEN_INITRD_DIR := $(LINUX_USER_DIR)/scripts
INITRD_MODULES_STAGING_DIR := $(GEN_INITRD_DIR)/modules
DVKM_DIR := $(MAKEF_DIR)/Damn_Vulnerable_Kernel_Module

# Artifacts
LINUX_AGENT_CONFIG := $(LINUX_AGENT_DIR)/.config
LINUX_AGENT_BZIMAGE := $(LINUX_AGENT_DIR)/arch/x86/boot/bzImage
KAFL_INITRD_PATH := $(GEN_INITRD_DIR)/kafl_initrd.cpio.gz
DVKM_PATH := $(DVKM_DIR)/dvkm.ko
TEST_DVKM := $(DVKM_DIR)/test_dvkm

# Sanitizers to build the kernel and the module with, each one a fragment in
# configs/. The choice is remembered: a plain "make" keeps the last one.
#   make SANITIZERS="kasan ubsan"
#   make SANITIZERS=                # back to no sanitizer
SANITIZERS_STAMP := $(MAKEF_DIR)/.sanitizers
SANITIZERS ?= $(file <$(SANITIZERS_STAMP))
ifneq ($(strip $(SANITIZERS)),$(strip $(file <$(SANITIZERS_STAMP))))
.PHONY: $(SANITIZERS_STAMP)
endif
CONFIG_FRAGMENTS := $(patsubst %,$(MAKEF_DIR)/configs/%.config,base $(SANITIZERS))

# Kernel build jobs: a KASAN build takes about 500 MB per job
JOBS ?= $(shell nproc)

# Build and fuzz in Docker, DOCKER=0 (or no Docker) on the host:
#   make fuzz
#   make kafl ARGS="cov --resume --input $KAFL_WORKDIR"
include $(LINUX_USER_DIR)/../docker.mk

.PHONY: all image clean fuzz kafl module links FORCE

ifeq ($(DOCKER),1)
# this Makefile again, inside the image
all: image
	$(DOCKER_RUN) kafl-targets make DOCKER=0 SANITIZERS="$(SANITIZERS)" JOBS=$(JOBS)

image:
	$(MAKE) -C $(TARGETS_DIR) image
else
all: $(KAFL_INITRD_PATH) module links
endif

$(SANITIZERS_STAMP):
	echo "$(strip $(SANITIZERS))" > $@

# Configure the kernel, again when the sanitizers or a fragment change
$(LINUX_AGENT_CONFIG): $(CONFIG_FRAGMENTS) $(SANITIZERS_STAMP)
	$(MAKE) -C $(LINUX_AGENT_DIR) x86_64_defconfig
	cd $(LINUX_AGENT_DIR) && ./scripts/kconfig/merge_config.sh .config $(CONFIG_FRAGMENTS)

# Build kernel bzImage. Always handed to kbuild, which tracks the kernel
# sources: what depends on the bzImage is rebuilt only when it changed.
$(LINUX_AGENT_BZIMAGE): $(LINUX_AGENT_CONFIG) FORCE
	# options new to an updated kernel take their default
	$(MAKE) -C $(LINUX_AGENT_DIR) olddefconfig
	$(MAKE) -C $(LINUX_AGENT_DIR) -j $(JOBS)

FORCE:

# Build initrd, with the modules of that kernel
$(KAFL_INITRD_PATH): $(LINUX_AGENT_BZIMAGE)
	rm -rf $(INITRD_MODULES_STAGING_DIR)
	$(MAKE) -C $(LINUX_AGENT_DIR) modules_install INSTALL_MOD_PATH=$(INITRD_MODULES_STAGING_DIR)
	rm -f $@
	$(MAKE) -C $(GEN_INITRD_DIR)

# Build dvkm.ko (and test_dvkm): kbuild tracks the sources and the kernel config
module: $(LINUX_AGENT_BZIMAGE)
	$(MAKE) -C $(DVKM_DIR) KRN_SOURCES=$(LINUX_AGENT_DIR)

# Create symlinks in sharedir/
links:
	mkdir -p $(MAKEF_DIR)/sharedir
	ln -sf $(DVKM_PATH) $(MAKEF_DIR)/sharedir/dvkm.ko
	ln -sf $(TEST_DVKM) $(MAKEF_DIR)/sharedir/fuzz_dvkm

# Clean all
clean:
	-$(MAKE) -C $(GEN_INITRD_DIR) $@
	# vmcall goes into the initrd, with the libc of where it was built
	-$(MAKE) -C $(LINUX_USER_DIR)/vmcall $@
	-$(MAKE) -C $(DVKM_DIR) KRN_SOURCES=$(LINUX_AGENT_DIR) $@
	-$(MAKE) -C $(LINUX_AGENT_DIR) $@
	rm -f $(SANITIZERS_STAMP)

fuzz: ARGS ?= fuzz --purge
fuzz: all kafl

# any kafl command on the current build
kafl:
	mkdir -p $(KAFL_WORKDIR)
	$(KAFL) $(ARGS)
