# Linux userland targets

Agents running in the userland of a Linux guest. They share one kernel, the
[agent kernel](https://github.com/Wenzel/kafl.linux/tree/agent_tutorial_v7.4)
(hprintf as printk, panic and KASAN hypercalls), and one busybox initrd.

| target                     | what is fuzzed                                           |
|----------------------------|----------------------------------------------------------|
| [dvkm](dvkm)               | the Damn Vulnerable Kernel Module, through its ioctls    |
| [fs_fuzzer](fs_fuzzer)     | ext4: the payload is mounted as a disk image             |
| [forkserver](forkserver)   | a userspace binary (bison), fork server in `LD_PRELOAD`  |
| [vmcall](vmcall)           | nothing: prints the host configuration, `make test` checks the file transfers |

[exit_test](exit_test) is not one of them: it is the agent of `exitcheck.py`
in the QEMU-Nyx tools, and `make` there builds its initrd for a stock kernel.

## Build and fuzz

Both run in Docker by default, so the host needs Docker and `/dev/kvm` only:
the build in the `kafl-targets` image (built on first use), kAFL in
`ghcr.io/wenzel/kafl`. Without a reachable Docker daemon, or with `DOCKER=0`,
both run on the host: the [Dockerfile](../Dockerfile) lists the packages of
the build, kAFL comes from its environment (`make env` in the kAFL
repository).

```shell
cd dvkm
make                    # kernel, initrd and the target
make fuzz               # the same, then kafl fuzz
make fuzz ARGS="fuzz --purge -p 4"
make kafl ARGS=gui                                      # campaign status
make kafl ARGS="cov --resume --input $KAFL_WORKDIR"     # coverage of the corpus
make DOCKER=0 fuzz      # on the host
```

The kernel submodule is fetched on the first `make`. The campaign is kept on
the host in `KAFL_WORKDIR`, `/dev/shm/kafl_$USER` unless set. A build tree
belongs to Docker or to the host: `make distclean` before switching.

## Sanitizers

The kernel is built with the sanitizers named in `SANITIZERS`, each one a
fragment in [configs](configs). The kernel is shared by the targets and the
choice is remembered:

```shell
make SANITIZERS="kasan ubsan"
make SANITIZERS=                # back to no sanitizer
```

A KASAN report reaches kAFL as `kasan`; an oops, or a warning or UBSAN report
with `panic_on_warn=1` on the kernel command line (see
[dvkm/kafl.yaml](dvkm/kafl.yaml)), as `crash`.

## Adding a target

How a guest starts: `init` runs `loader.sh`, which gets `agent.sh` from the
target's sharedir with `vmcall hget` and runs it. `agent.sh` gets everything
else the same way. A new target is a directory with:

```diff
 linux-user/mytarget/
+├── Makefile            # TARGET := mytarget, include ../target.mk, a clean rule
+├── kafl.yaml           # sharedir, qemu_kernel, qemu_initrd: copy vmcall/kafl.yaml
+├── sharedir/agent.sh   # vmcall hget -x -o /fuzz mytarget; /fuzz/mytarget
+└── src/mytarget.c      # the agent, linked static with libnyx_agent
```

[target.mk](target.mk) describes what a Makefile can set.
