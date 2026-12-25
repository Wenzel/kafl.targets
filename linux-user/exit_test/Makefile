# Not a fuzzing target: exitcheck.py of the QEMU-Nyx tools runs it, on a stock
# kernel (--kernel) with this initrd.
include ../Makefile.inc

all: exit_test.cpio.gz

exit_test: src/exit_test.c $(LIBNYX_AGENT)
	$(AGENT_CC)

exit_test.cpio.gz: exit_test $(VMCALL)
	$(GEN_INITRD) $@ $^

clean:
	rm -f exit_test exit_test.cpio.gz

.PHONY: all clean
