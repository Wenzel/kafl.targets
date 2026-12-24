# Build the targets, natively or inside the Docker image (make docker-<target>).
# Fuzzing needs the kAFL host stack, or Docker for Zephyr and DVKM: see each
# target's README.

IMAGE ?= kafl-targets
DOCKER_RUN = docker run --rm -u $$(id -u):$$(id -g) -e HOME=/tmp -v $(CURDIR):/src -w /src

.PHONY: all linux-user windows uefi zephyr dvkm image image-zephyr

all: linux-user windows uefi

linux-user:
	$(MAKE) -C linux-user/vmcall static vmcall.cpio.gz
	$(MAKE) -C linux-user/fs_fuzzer static fs_fuzzer.cpio.gz
	$(MAKE) -C linux-user/exit_test static exit_test.cpio.gz
	$(MAKE) -C linux-user/forkserver release forkserver.cpio.gz

windows:
	$(MAKE) -C windows_x86_64 compile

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

docker-%: image
	$(DOCKER_RUN) $(IMAGE) make $*
