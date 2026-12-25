# Fork server preloaded into a userspace binary, here bison. See ../target.mk.
FUZZ_ARGS := fuzz --purge -t 2 -ts 1 --log-hprintf

include ../target.mk

build: forkserver.cpio.gz

# with ASAN: AGENT_CFLAGS="-g -O0 -fsanitize=address,undefined", and libasan
# ahead of forkserver.so in the LD_PRELOAD of agent.sh
forkserver.so: src/forkserver.c $(LIBNYX_AGENT)
	$(CC) $(NYX_CFLAGS) $(AGENT_CFLAGS) -shared -fPIC $< -o $@ -ldl $(LIBNYX_AGENT)

# its own initrd: bison is dynamic and comes with its libraries. After the
# shared one, for the kernel modules.
forkserver.cpio.gz: forkserver.so $(VMCALL) /usr/bin/bison | $(INITRD)
	$(GEN_INITRD) $@ $^

clean:
	rm -f forkserver.so forkserver.cpio.gz

tags:
	ctags -R src ../../nyx_api.h

.PHONY: tags
