# Building agents for linux-user/: libnyx_agent, vmcall, the initrd generator.
# A fuzzing target includes target.mk, which brings this file along.
LINUX_USER_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))

LIBNYX_AGENT_ROOT := $(LINUX_USER_DIR)/libnyx_agent
LIBNYX_AGENT := $(LIBNYX_AGENT_ROOT)/libnyx_agent.a
VMCALL := $(LINUX_USER_DIR)/vmcall/vmcall

NYX_CFLAGS := -Wall -I$(LINUX_USER_DIR)/.. -I$(LIBNYX_AGENT_ROOT)/src
#   make AGENT_CFLAGS="-g -O0 -DDEBUG"
AGENT_CFLAGS ?= -g -O2
# static: the initrd has busybox and no libc
AGENT_CC = $(CC) $(NYX_CFLAGS) $(AGENT_CFLAGS) -static -o $@ $< $(LIBNYX_AGENT)

# gen_initrd.sh <initrd> [files for /fuzz]. Outside the kAFL virtualenv:
# lddtree is a python script on system packages.
GEN_INITRD := env -u VIRTUAL_ENV -u PATH $(LINUX_USER_DIR)/scripts/gen_initrd.sh

.DEFAULT_GOAL := all
.PHONY: FORCE
FORCE:

$(LIBNYX_AGENT): FORCE
	$(MAKE) -C $(LIBNYX_AGENT_ROOT)

$(VMCALL): $(LINUX_USER_DIR)/vmcall/src/vmcall.c $(LIBNYX_AGENT)
	$(AGENT_CC)
