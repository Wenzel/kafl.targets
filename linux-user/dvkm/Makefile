# Damn Vulnerable Kernel Module, see ../target.mk for the goals
DVKM_DIR := $(CURDIR)/Damn_Vulnerable_Kernel_Module
SUBMODULES := $(DVKM_DIR)

include ../target.mk

# dvkm.ko and its agent: kbuild tracks the sources and the kernel config.
# The agent static: the initrd has no libc.
build: | $(DVKM_DIR)/Makefile
	CFLAGS=-static $(MAKE) -C $(DVKM_DIR) KRN_SOURCES=$(LINUX_AGENT_DIR)
	ln -sf $(DVKM_DIR)/dvkm.ko sharedir/dvkm.ko
	ln -sf $(DVKM_DIR)/test_dvkm sharedir/fuzz_dvkm

clean:
	-$(MAKE) -C $(DVKM_DIR) KRN_SOURCES=$(LINUX_AGENT_DIR) $@
	rm -f sharedir/dvkm.ko sharedir/fuzz_dvkm
