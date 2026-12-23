# Build the targets, natively or inside the Docker image (make docker-<target>).
# Fuzzing needs the kAFL host stack: see each target's README.

IMAGE ?= kafl-targets
DOCKER_RUN = docker run --rm -u $$(id -u):$$(id -g) -e HOME=/tmp -v $(CURDIR):/src -w /src

.PHONY: all linux-user windows uefi zephyr image image-zephyr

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
	./zephyr_x86_32/run.sh build TEST

image:
	docker build --target targets -t $(IMAGE) .

image-zephyr:
	docker build --target zephyr -t $(IMAGE)-zephyr .

docker-zephyr: image-zephyr
	$(DOCKER_RUN) $(IMAGE)-zephyr make zephyr

docker-%: image
	$(DOCKER_RUN) $(IMAGE) make $*
