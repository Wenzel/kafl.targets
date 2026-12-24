# Build one of the agents in src/target_<APP>.c:
#   make APP=json
# Needs ZEPHYR_BASE and the Zephyr SDK: "make docker-zephyr" in the parent
# directory brings both.
APP ?= test

.PHONY: all clean

all:
	cmake -GNinja -B build -DBOARD=qemu_x86/atom/nommu -DAPP=$(APP)
	ninja -C build

clean:
	rm -rf build
