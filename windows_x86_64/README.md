# Windows Target

➡️ Checkout the official [kAFL Windows Target tutorial](https://intellabs.github.io/kAFL/tutorials/windows/index.html) !

`make` builds the harnesses and the vulnerable driver with mingw-w64, in Docker
or with `DOCKER=0` on the host (packages in the [Dockerfile](../Dockerfile)).
The driver is signed with a throwaway test certificate; the guest needs no
compiler, only the test signing mode that the [template](../templates/windows)
enables.
