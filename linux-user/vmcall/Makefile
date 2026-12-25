# vmcall, the hypercall tool of the initrd: target.mk builds it. As a target,
# its agent.sh prints the host configuration and returns.
FUZZ_ARGS := fuzz --purge -v --log

include ../target.mk

# hget, hpush and hcat against test_agent.sh
test: all
	rm -rf testshare
	@mkdir testshare
	@dd if=/dev/random bs=1k count=1024 of=testshare/test_1M.bin
	@dd if=/dev/random bs=1k count=2048 of=testshare/test_2M.bin
	@dd if=/dev/random bs=1b count=4097 of=testshare/test_4.1K.bin
	@dd if=/dev/random bs=1b count=4095 of=testshare/test_3.9K.bin
	@dd if=/dev/random bs=1b count=4096 of=testshare/test_4K.bin
	@dd if=/dev/random bs=1b count=2048 of=testshare/test_2K.bin
	@echo foobar > testshare/foo
	@cd testshare && md5sum test_*bin > test_md5sums
	@cp test_agent.sh testshare/agent.sh
	$(MAKE) kafl ARGS="$(FUZZ_ARGS) --sharedir $(CURDIR)/testshare"
	@cp testshare/test_md5sums $(KAFL_WORKDIR)/dump/test_md5sums
	@cd $(KAFL_WORKDIR)/dump/ && md5sum -c test_md5sums || echo "hpush/hget fail!"
	@test $$(grep -c foobar $(KAFL_WORKDIR)/dump/foo) -eq 3 || echo "hcat fail!"

clean:
	rm -f vmcall
	rm -rf testshare

tags:
	ctags -R src ../../nyx_api.h

.PHONY: tags test
