# Windows Target

➡️ Checkout the official [kAFL Windows Target tutorial](https://intellabs.github.io/kAFL/tutorials/windows/index.html) !

`make` builds the harnesses with mingw-w64 and the driver with clang, in Docker
or with `DOCKER=0` on the host (packages in the [Dockerfile](../Dockerfile)).
The driver is signed with a throwaway test certificate; the guest needs no
compiler, only the test signing mode that the [template](../templates/windows)
enables.

The driver target is [HEVD](https://github.com/hacksysteam/HackSysExtremeVulnerableDriver),
the HackSys Extreme Vulnerable Driver, unmodified, as a submodule. The harness
reads its input as a sequence of ioctls, `[ioctl: 1 byte][size: 2 bytes][buffer]`,
the first byte picking one of 21 of HEVD's 29. `make provision_driver` enables Driver
Verifier on it, to catch the pool overflows and use-after-frees that would
corrupt the kernel silently.
