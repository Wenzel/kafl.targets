# Filesystem fuzzer: mounts the payload as an ext4 image. See ../target.mk.
TARGET := fs_fuzzer
FUZZ_ARGS = fuzz --purge --seed-dir $(CURDIR)/seeds -t 4 -ts 2 -tc -p 2 \
	--redqueen --grimoire --radamsa -D --funky --log-hprintf

include ../target.mk

build: seeds

seeds:
	mkdir seeds
	mkfs.ext4 seeds/test_256.ext4 256
	mkfs.ext4 seeds/test_260.ext4 260
	mkfs.ext4 seeds/test_280.ext4 280

clean:
	rm -f sharedir/$(TARGET)
	rm -rf seeds

tags:
	ctags -R src ../../nyx_api.h

.PHONY: tags
