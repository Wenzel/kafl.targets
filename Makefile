# Build the targets, natively or inside the Docker image (make docker-<target>).
# Fuzzing needs the kAFL host stack, or Docker for Zephyr and linux-user: see
# each target's README.

IMAGE ?= kafl-targets
include docker.mk

.PHONY: all linux-user windows uefi zephyr dvkm image image-zephyr

all: linux-user windows uefi

linux-user:
	$(MAKE) -C linux-user/exit_test
	$(MAKE) -C linux-user/vmcall DOCKER=0
	$(MAKE) -C linux-user/fs_fuzzer DOCKER=0
	$(MAKE) -C linux-user/forkserver DOCKER=0
	$(MAKE) -C linux-user/dvkm DOCKER=0

windows:
	$(MAKE) -C windows_x86_64 DOCKER=0

uefi:
	cd uefi_ovmf_64 && ./run.sh edk2 && ./run.sh dxe_null && ./run.sh app

zephyr:
	$(MAKE) -C zephyr_x86_32 DOCKER=0

dvkm:
	$(MAKE) -C linux-user/dvkm DOCKER=0

image:
	docker build --target targets -t $(IMAGE) .

image-zephyr:
	docker build --target zephyr -t $(IMAGE)-zephyr .

docker-zephyr:
	$(MAKE) -C zephyr_x86_32 DOCKER=1

docker-dvkm:
	$(MAKE) -C linux-user/dvkm DOCKER=1

docker-windows:
	$(MAKE) -C windows_x86_64 DOCKER=1

docker-%: image
	$(DOCKER_RUN) $(IMAGE) make $*
