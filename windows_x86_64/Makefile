# The two harnesses, built with mingw-w64, and HEVD, built with clang, into
# bin/, in Docker. DOCKER=0, or no Docker, builds on the host: the packages are
# in ../Dockerfile. The provision_* targets install them in the guest.
SHELL := /bin/bash

include ../docker.mk

CUR_DIR := $(shell dirname $(realpath $(firstword $(MAKEFILE_LIST))))
ROOT_DIR := $(CUR_DIR)/../

MINGW_CC := x86_64-w64-mingw32-gcc -Wall
MINGW_DDK ?= /usr/x86_64-w64-mingw32/include/ddk
HEVD_DIR := $(CUR_DIR)/HackSysExtremeVulnerableDriver

.PHONY: all clean ansible init provision_userspace provision_driver

ifeq ($(DOCKER),1)
all: $(HEVD_DIR)/README.md
	$(MAKE) -C .. image
	$(DOCKER_RUN) kafl-targets make DOCKER=0
else
all: bin/userspace/selffuzz_test.exe bin/driver/vuln_test.exe bin/driver/HEVD.sys
endif

$(HEVD_DIR)/README.md:
	git -C $(ROOT_DIR) submodule update --init --depth 1 $(HEVD_DIR)

bin/userspace/selffuzz_test.exe: src/userspace/selffuzz_test.c ../nyx_api.h
	mkdir -p $(@D)
	$(MINGW_CC) $< -I ../ -o $@ -mwindows

bin/driver/vuln_test.exe: src/driver/vuln_test.c ../nyx_api.h
	mkdir -p $(@D)
	$(MINGW_CC) $< -I ../ -o $@ -lntdll -lpsapi

# clang, as HEVD catches bad user pointers with __try/__except, which GCC does
# not compile. Without -fasync-exceptions and -fno-builtin, clang only catches
# what a call raises, and not memcpy: a bad pointer would be a bug check.
# -w: the warnings are upstream's. Not optimized: the copy into a buffer that
# is never read, which is the stack overflow, would be removed.
# Test signing mode, which the template enables, still refuses an unsigned
# driver (error 577), but takes any self-signed certificate, without installing
# it in the guest: a new one on each build, its key deleted right after.
bin/driver/HEVD.sys: src/driver/hevd_compat.h | $(HEVD_DIR)/README.md
	mkdir -p $(@D)
	tmp=$$(mktemp -d) && trap 'rm -rf "$$tmp"' EXIT && \
	clang --target=x86_64-w64-windows-gnu -fms-extensions -fasync-exceptions -fno-builtin -w \
		-include $< -I $(MINGW_DDK) \
		$(HEVD_DIR)/Driver/HEVD/Windows/*.c -o $$tmp/driver.sys -fuse-ld=lld -shared -nostdlib \
		-Wl,--subsystem,native,--entry,DriverEntry -lntoskrnl && \
	openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=kAFL test signing" \
		-addext extendedKeyUsage=codeSigning -keyout $$tmp/key.pem -out $$tmp/cert.pem && \
	osslsigncode sign -h sha256 -certs $$tmp/cert.pem -key $$tmp/key.pem \
		-in $$tmp/driver.sys -out $$tmp/signed.sys && \
	mv $$tmp/signed.sys $@

clean:
	rm -rf bin

$(ROOT_DIR)/venv/bin/ansible-playbook:
	python3 -m venv $(ROOT_DIR)/venv
	$(ROOT_DIR)/venv/bin/python -m pip install ansible==7.1.0 pywinrm

ansible: $(ROOT_DIR)/venv/bin/ansible-playbook

# The snapshot is of the halted VM: restored running, the guest keeps a DHCP
# lease that the host has forgotten an hour later, and Vagrant finds no address.
init:
	vagrant up --no-provision
	vagrant halt
	vagrant snapshot save 'ready_provision'

provision_userspace: all ansible
	vagrant snapshot restore 'ready_provision'
	vagrant up --no-provision
	TARGET_HARNESS='userspace' vagrant provision
	vagrant halt

provision_driver: all ansible
	vagrant snapshot restore 'ready_provision'
	vagrant up --no-provision
	TARGET_HARNESS='driver' vagrant provision
	vagrant halt
