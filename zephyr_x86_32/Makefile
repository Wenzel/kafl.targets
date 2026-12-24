# Build one of the agents in src/target_<APP>.c and fuzz it, both in Docker:
#   make APP=json fuzz
#   make kafl ARGS="cov --resume --input $KAFL_WORKDIR"
# DOCKER=0 runs both on the host instead: the build needs ZEPHYR_BASE and the
# Zephyr SDK, kafl its environment ("make env" in the kAFL repository).
APP ?= test
DOCKER ?= 1
KAFL_IMAGE ?= ghcr.io/wenzel/kafl:latest
KAFL_WORKDIR ?= /dev/shm/kafl_$(USER)

ifeq ($(DOCKER),1)
# the repository at its host path: nyx_api.h is above this directory, and the
# paths in the ELF and in kafl.yaml stay valid on the host
RUN = docker run --rm -u $$(id -u):$$(id -g) -e HOME=/tmp -e PWD=$(CURDIR) \
	-v $(abspath ..):$(abspath ..) -w $(CURDIR)
BUILD = $(RUN) kafl-targets-zephyr
# /dev/kvm for the VM, PERFMON for Intel PT through perf on a stock KVM host
KAFL = $(RUN) $$([ -t 1 ] && echo -it) --device /dev/kvm --group-add $$(stat -c %g /dev/kvm) \
	--cap-add PERFMON -e KAFL_WORKDIR=$(KAFL_WORKDIR) -v $(KAFL_WORKDIR):$(KAFL_WORKDIR) $(KAFL_IMAGE)
IMAGE = image
else
KAFL = kafl
endif

.PHONY: all image fuzz kafl clean

all: $(IMAGE)
	$(BUILD) cmake -GNinja -B build -DBOARD=qemu_x86/atom/nommu -DAPP=$(APP)
	$(BUILD) ninja -C build

image:
	$(MAKE) -C .. image-zephyr

fuzz: ARGS ?= fuzz --purge --redqueen --grimoire
fuzz: all kafl

# any kafl command on the current build
kafl:
	mkdir -p $(KAFL_WORKDIR)
	$(KAFL) $(ARGS)

clean:
	rm -rf build
