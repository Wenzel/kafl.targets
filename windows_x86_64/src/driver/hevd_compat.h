/* HEVD is written for MSVC: what clang needs to build it with the mingw-w64
 * headers, included before each of its sources. */

/* mingw-w64 defines these two in every object: duplicate symbols at link */
#define __INTRINSIC_DEFINED_InterlockedBitTestAndSet
#define __INTRINSIC_DEFINED_InterlockedBitTestAndReset
#include <ntddk.h>

/* HEVD's DbgPrint(Format, ...) expands to "Format, __VA_ARGS__", which only
 * MSVC accepts without arguments. Its log is not needed to fuzz. */
#define DbgPrintEx(...) ((void)0)
