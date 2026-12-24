# kAFL for Zephyr Example

Example agents to get started with fuzzing Zephyr with kAFL. The agent in
[src/main.c](src/main.c) is built with one target at a time:

| `APP`  | target                                                        |
|--------|---------------------------------------------------------------|
| `test` | [guarded `k_panic()` / `k_oops()`](src/target_test.c), default |
| `json` | [`json_obj_parse()`](src/target_json.c)                       |
| `fs`   | [FatFs](src/target_fs.c): the payload is the disk image       |

## Build and fuzz

Both run in Docker by default, so the host needs Docker and `/dev/kvm` only:
the build in an image holding the Zephyr workspace and SDK (built on first
use), kAFL in `ghcr.io/wenzel/kafl`.

```shell
make                    # build APP=test
make APP=json fuzz      # build, then kafl fuzz --purge --redqueen --grimoire
```

[kafl.yaml](kafl.yaml) holds the VM settings, so the other kAFL commands take
the same ones. `make kafl ARGS=...` runs any of them on the current build:

```shell
make fuzz ARGS="fuzz --purge -p 4"
make kafl ARGS=gui                                          # campaign status
make kafl ARGS="cov --resume --input $KAFL_WORKDIR"         # coverage of the corpus
make kafl ARGS="debug --resume --action single --input $KAFL_WORKDIR/corpus/crash/payload_00001"
make kafl ARGS="debug --resume --action noise --input $KAFL_WORKDIR/corpus/regular/payload_00001"
```

The campaign is kept on the host in `KAFL_WORKDIR`, `/dev/shm/kafl_$USER`
unless set.

The app runs on `qemu_x86/atom/nommu`: QEMU-Nyx cannot walk 32-bit page tables.

A Zephyr fatal error ends in `k_sys_fatal_error_handler()`: kAFL records an
oops as `kasan`, anything else (panic, CPU exception, assert, stack canary) as
`crash`. The agent submits the image's text section as the trace region, so no
`-ip0` is needed.

## Without Docker

`DOCKER=0` runs the same commands on the host: the build needs `ZEPHYR_BASE`
and the Zephyr SDK (the [Dockerfile](../Dockerfile) shows the setup), `kafl`
its environment (`make env` in the kAFL repository).

```shell
make DOCKER=0 APP=json fuzz
```

A build directory belongs to one of the two: `make clean` before switching.

## GDB

With kAFL on the host, start the VM halted in a workdir of its own and attach.
QEMU reports x86-64 registers, so the 32-bit ELF is loaded for its symbols only:

```shell
kafl debug -w /dev/shm/kafl_zephyr_gdb --purge --action gdb --input <payload>
gdb -ex 'target remote :1234' -ex 'add-symbol-file build/zephyr/zephyr.elf' \
    -ex 'hbreak main' -ex 'continue'
```

Breakpoints are hit up to the root snapshot (`Target init done...`), not in the
fuzzing loop behind it.
