# Build one of the agents in src/target_<APP>.c and fuzz it, both in Docker:
#   make APP=json fuzz
#   make kafl ARGS="cov --resume --input $KAFL_WORKDIR"
# DOCKER=0, or no Docker, runs both on the host instead: the build needs
# ZEPHYR_BASE and the Zephyr SDK, kafl its environment ("make env" in kAFL).
APP ?= test

include ../docker.mk

ifeq ($(DOCKER),1)
BUILD = $(DOCKER_RUN) kafl-targets-zephyr
IMAGE = image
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
