all: debug

include ../Makefile.inc
include $(LIBNYX_AGENT_ROOT)/Makefile.inc

TARGET=exit_test

CFLAGS += -Wall -I$(NYX_INCLUDE_PATH) -I$(LIBNYX_AGENT_INCLUDE)
LIBS += $(LIBNYX_AGENT_STATIC)

release: static

static: CFLAGS += -static -O2
static: $(TARGET)

debug: CFLAGS += -g -O0 -DDEBUG
debug: $(TARGET)

../vmcall/vmcall:
	$(MAKE) -C $$(dirname $@)

$(TARGET): LIBNYX_AGENT_BUILD
$(TARGET): src/$(TARGET).c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $< $(LIBS)

$(TARGET).cpio.gz: $(TARGET) ../vmcall/vmcall
	../scripts/gen_initrd.sh $@ $^

clean:
	rm -f $(TARGET) $(TARGET).cpio.gz

.PHONY: clean
