# kAFL/Nyx Target Components

Example code for targeting different kernels and firmware in kAFL/Nyx.

## Build

Each target builds inside a Docker image holding its toolchain, with the
outputs written back to this checkout:

```shell
make docker-linux-user   # linux-user/ agents and their initrd images
make docker-windows      # windows_x86_64/ binaries (mingw)
make docker-uefi         # uefi_ovmf_64/ firmware and harness (clones edk2)
make docker-zephyr       # zephyr_x86_32/ agent, APP=test|json|fs (large image)
```

`make <target>` without the `docker-` prefix runs the same build natively;
the `Dockerfile` lists the packages it needs. Fuzzing runs on the host with
the kAFL stack, as described in each target's README; the Zephyr target runs
kAFL in Docker as well.

## Hypercalls

`nyx_api.h` is the agent interface. `kAFL_hypercall()` picks the hypercall
instruction from the Nyx vCPU model: `vmcall` on a host with the Nyx KVM
module, the VMware backdoor (`outl` to port `0x5658`) on a stock KVM host
loaded with `enable_vmware_backdoor=y`.

