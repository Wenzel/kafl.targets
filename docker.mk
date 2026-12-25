# Docker for the targets' Makefiles, used when a Docker daemon answers:
#   $(DOCKER_RUN) <image> <cmd>   <cmd> in <image>, from the current directory
#   $(KAFL) <args>                kafl from $(KAFL_IMAGE), on /dev/kvm
# DOCKER=0, or no Docker, runs both on the host: kafl from its environment
# ("make env" in the kAFL repository).
TARGETS_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
KAFL_IMAGE ?= ghcr.io/wenzel/kafl:latest
KAFL_WORKDIR ?= /dev/shm/kafl_$(USER)

ifndef DOCKER
DOCKER := $(shell docker info >/dev/null 2>&1 && echo 1 || echo 0)
ifeq ($(DOCKER),0)
$(info Docker not available: building and fuzzing on the host)
endif
endif

# the repository at its host path: the paths in the build outputs and in
# kafl.yaml stay valid on both sides. The host's name: a random one would end
# up in the kernel and relink it on every build.
DOCKER_RUN = docker run --rm -h $$(hostname) -u $$(id -u):$$(id -g) -e HOME=/tmp -e PWD=$(CURDIR) \
	-v $(TARGETS_DIR):$(TARGETS_DIR) -w $(CURDIR)

ifeq ($(DOCKER),1)
# /dev/kvm for the VM, PERFMON for Intel PT through perf on a stock KVM host.
# On a terminal, -it: Ctrl-C reaches kafl through the container's tty. Tested on
# stdin, as stdout is the pipe of the command substitution.
KAFL = $(DOCKER_RUN) $$([ -t 0 ] && echo -it) --device /dev/kvm --group-add $$(stat -c %g /dev/kvm) \
	--cap-add PERFMON -e KAFL_WORKDIR=$(KAFL_WORKDIR) -v $(KAFL_WORKDIR):$(KAFL_WORKDIR) $(KAFL_IMAGE)
else
# kafl.yaml finds the target through PWD, also under "make -C"
KAFL = PWD=$(CURDIR) KAFL_WORKDIR=$(KAFL_WORKDIR) kafl
endif
