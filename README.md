# kAFL/Nyx Target Components

Example code for targeting different kernels and firmware in kAFL/Nyx.

## Build

Each target builds inside a Docker image holding its toolchain, with the
outputs written back to this checkout:

```shell
make docker-linux-user   # linux-user/ kernel, initrd and agents
make docker-windows      # windows_x86_64/ harnesses and signed driver (mingw)
make docker-uefi         # uefi_ovmf_64/ firmware and harness (clones edk2)
make docker-zephyr       # zephyr_x86_32/ agent, APP=test|json|fs (large image)
make docker-dvkm         # linux-user/dvkm/ only
```

`make <target>` without the `docker-` prefix runs the same build natively;
the `Dockerfile` lists the packages it needs. Fuzzing runs on the host with
the kAFL stack, as described in each target's README.

The Zephyr and [linux-user](linux-user) targets also run kAFL in Docker, from
`ghcr.io/wenzel/kafl`, so the host needs Docker and `/dev/kvm` only. From
their directory:

```shell
make fuzz                                   # build, then kafl fuzz
make kafl ARGS="cov --resume --input $KAFL_WORKDIR"
make DOCKER=0 fuzz                          # both on the host
```

Without a reachable Docker daemon they fall back to the host. The repository
is mounted at its host path, so the paths in the build outputs and in
`kafl.yaml` hold on both sides. A build tree belongs to one of the two:
`make clean` before switching.

## Hypercalls

`nyx_api.h` is the agent interface. `kAFL_hypercall()` picks the hypercall
instruction from the Nyx vCPU model: `vmcall` on a host with the Nyx KVM
module, the VMware backdoor (`outl` to port `0x5658`) on a stock KVM host
loaded with `enable_vmware_backdoor=y`.

