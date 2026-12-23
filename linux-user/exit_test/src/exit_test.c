// SPDX-License-Identifier: MIT
/*
 * exit_test - end an execution in every way the hypervisor has to detect.
 *
 * The first payload byte selects how the execution ends (see run_case()).
 * The host side is exitcheck.py in the QEMU-Nyx tools: it replays every
 * case, each followed by a plain release that must find the guest restored.
 */

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/reboot.h>

#include "nyx_api.h"
#include "nyx_agent.h"

/* linker symbols: the text of this (static) binary is the traced range */
extern char __executable_start[], etext[];

static void write_file(const char *path, const char *val)
{
	int fd = open(path, O_WRONLY);

	if (fd < 0 || write(fd, val, strlen(val)) < 0)
		hprintf("exit_test: %s: %s\n", path, strerror(errno));
}

/* A case that returns from here did not end the execution: it is released. */
static void run_case(uint8_t id)
{
	static char msg[] __attribute__((aligned(PAGE_SIZE))) =
		"exit_test: extended panic\n";

	switch (id) {
	case 'P': /* panic hypercall, 1 = user mode */
		hypercall(HYPERCALL_KAFL_PANIC, 1);
		break;
	case 'E':
		hypercall(HYPERCALL_KAFL_PANIC_EXTENDED, (uintptr_t)msg);
		break;
	case 'K':
		hypercall(HYPERCALL_KAFL_KASAN, 0);
		break;
	case 'B': /* hang, vCPU busy in ring 3 */
		for (;;)
			;
	case 'S': /* hang, vCPU idle */
		for (;;)
			pause();
	case 'o': /* as 'O', but panic() reboots instead of spinning */
		write_file("/proc/sys/kernel/panic", "-1");
		/* fall through */
	case 'O': /* kernel oops, a panic with oops=panic */
		write_file("/proc/sysrq-trigger", "c");
		break;
	case 't': /* reset by triple fault instead of the ACPI reset register */
		write_file("/sys/kernel/reboot/type", "triple");
		/* fall through */
	case 'r':
		reboot(RB_AUTOBOOT);
		break;
	case 'p':
		reboot(RB_POWER_OFF);
		break;
	case 'h': /* vCPU halted for good, interrupts off */
		reboot(RB_HALT_SYSTEM);
		break;
	case 'z': /* ACPI S3 */
		write_file("/sys/power/state", "mem");
		break;
	}
}

int main(void)
{
	host_config_t host_config;
	agent_config_t agent_config = { 0 };
	kAFL_payload *pbuf;

	/* the decoder reads the traced code from guest memory */
	mlockall(MCL_CURRENT | MCL_FUTURE);

	hypercall(HYPERCALL_KAFL_ACQUIRE, 0);
	hypercall(HYPERCALL_KAFL_RELEASE, 0);

	hypercall(HYPERCALL_KAFL_GET_HOST_CONFIG, (uintptr_t)&host_config);
	if (host_config.host_magic != NYX_HOST_MAGIC ||
	    host_config.host_version != NYX_HOST_VERSION) {
		habort("exit_test: host magic/version mismatch");
		return 1;
	}
	agent_config.agent_magic = NYX_AGENT_MAGIC;
	agent_config.agent_version = NYX_AGENT_VERSION;
	agent_config.coverage_bitmap_size = host_config.bitmap_size;
	hypercall(HYPERCALL_KAFL_SET_AGENT_CONFIG, (uintptr_t)&agent_config);

	pbuf = malloc_resident_pages(host_config.payload_buffer_size / PAGE_SIZE);
	if (!pbuf) {
		habort("exit_test: no memory for the payload buffer");
		return 1;
	}
	hypercall(HYPERCALL_KAFL_GET_PAYLOAD, (uintptr_t)pbuf);
	/* ring 3 cannot read CR3: UINT64_MAX is "the caller of GET_PAYLOAD" */
	hypercall(HYPERCALL_KAFL_SUBMIT_CR3, UINT64_MAX);
	hrange_submit(0, (uintptr_t)__executable_start,
		      ((uintptr_t)etext + PAGE_SIZE - 1) & ~(uintptr_t)(PAGE_SIZE - 1));

	/* The first NEXT_PAYLOAD below takes the root snapshot. */
	drain_output();

	for (;;) {
		hypercall(HYPERCALL_KAFL_NEXT_PAYLOAD, 0);
		hypercall(HYPERCALL_KAFL_ACQUIRE, 0);
		if (pbuf->size > 0)
			run_case(pbuf->data[0]);
		hypercall(HYPERCALL_KAFL_RELEASE, 0);
	}
}
