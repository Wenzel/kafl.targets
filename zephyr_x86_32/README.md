# kAFL for Zephyr Example

Example agents to get started with fuzzing Zephyr with kAFL. The agent in
[src/main.c](src/main.c) is built with one target at a time:

| `APP`  | target                                                        |
|--------|---------------------------------------------------------------|
| `test` | [guarded `k_panic()` / `k_oops()`](src/target_test.c), default |
| `json` | [`json_obj_parse()`](src/target_json.c)                       |
| `fs`   | [FatFs](src/target_fs.c): the payload is the disk image       |

## Build

From the root of this repository, inside the Docker image holding the Zephyr
workspace and SDK:

```shell
make docker-zephyr            # APP=test
make docker-zephyr APP=json
```

Natively, with `ZEPHYR_BASE` set and the Zephyr SDK installed: `make APP=json`
in this directory. The [Dockerfile](../Dockerfile) shows the setup.

The app runs on `qemu_x86/atom/nommu`: QEMU-Nyx cannot walk 32-bit page tables.

## Fuzz

On the host, in the kAFL environment (`make env`) and from this directory:

```shell
kafl fuzz --purge --redqueen --grimoire -p 2
```

[kafl.yaml](kafl.yaml) holds the VM settings, so the other kAFL tools take the
same ones:

```shell
kafl gui                                                    # campaign status
kafl cov --resume --input $KAFL_WORKDIR                     # coverage of the corpus
kafl debug --resume --action gdb --input $KAFL_WORKDIR/corpus/crash/payload_00001
```

A Zephyr fatal error ends in `k_sys_fatal_error_handler()`: kAFL records an
oops as `kasan`, anything else (panic, CPU exception, assert, stack canary) as
`crash`. The agent submits the image's text section as the trace region, so no
`-ip0` is needed.
