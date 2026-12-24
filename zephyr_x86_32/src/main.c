/*
 * Copyright 2020 Intel Corporation
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include <zephyr/kernel.h>
#include <zephyr/fatal.h>
#include <zephyr/linker/linker-defs.h>

#include <stdint.h>
#include <string.h>

#include "../../nyx_api.h"
#include "target.h"

#define PAYLOAD_MAX_SIZE (128*1024)

/* GET_PAYLOAD requires a page-aligned buffer */
static uint8_t payload_buffer[PAYLOAD_MAX_SIZE] __attribute__((aligned(4096)));

static void agent_init(void)
{
	hprintf("Initiate fuzzer handshake...\n");

	kAFL_hypercall(HYPERCALL_KAFL_ACQUIRE, 0);
	kAFL_hypercall(HYPERCALL_KAFL_RELEASE, 0);

	kAFL_hypercall(HYPERCALL_KAFL_SUBMIT_CR3, 0);
	kAFL_hypercall(HYPERCALL_KAFL_USER_SUBMIT_MODE, KAFL_MODE_32);

	/* trace the whole image: no -ip0 to work out on the host */
	uint64_t range[3] = { (uintptr_t)__text_region_start,
			      ROUND_UP((uintptr_t)__text_region_end, 4096), 0 };
	kAFL_hypercall(HYPERCALL_KAFL_RANGE_SUBMIT, (uintptr_t)range);

	/* Request information on available (host) capabilites (not optional) */
	volatile host_config_t host_config;
	kAFL_hypercall(HYPERCALL_KAFL_GET_HOST_CONFIG, (uintptr_t)&host_config);
	if (host_config.host_magic != NYX_HOST_MAGIC ||
	    host_config.host_version != NYX_HOST_VERSION) {
		habort("GET_HOST_CONFIG magic/version mismatch!\n");
	}

	/* reserved guest memory must be at least as large as host SHM view */
	if (PAYLOAD_MAX_SIZE < host_config.payload_buffer_size) {
		habort("Insufficient guest payload buffer!\n");
	}

	/* submit agent configuration */
	volatile agent_config_t agent_config = {0};
	agent_config.agent_magic = NYX_AGENT_MAGIC;
	agent_config.agent_version = NYX_AGENT_VERSION;
	agent_config.agent_non_reload_mode = 1; // allow persistent
	agent_config.coverage_bitmap_size = host_config.bitmap_size;

	kAFL_hypercall(HYPERCALL_KAFL_SET_AGENT_CONFIG, (uintptr_t)&agent_config);
}

static void agent_run(void)
{
	kAFL_payload *payload = (kAFL_payload *)payload_buffer;

	/* touch the memory to ensure all pages are present in memory */
	memset(payload_buffer, 0, PAYLOAD_MAX_SIZE);

	kAFL_hypercall(HYPERCALL_KAFL_GET_PAYLOAD, (uintptr_t)payload_buffer);

	target_init();
	hprintf("Target init done...\n");

	while (1) {
		kAFL_hypercall(HYPERCALL_KAFL_NEXT_PAYLOAD, 0);
		kAFL_hypercall(HYPERCALL_KAFL_ACQUIRE, 0);
		target_entry(payload->data, payload->size);
		kAFL_hypercall(HYPERCALL_KAFL_RELEASE, 0);
	}
}

/*
 * Weak symbol in Zephyr: every fatal error ends here. An oops is reported as
 * a KASAN finding, anything else (panic, CPU exception, stack check) as a crash.
 */
void k_sys_fatal_error_handler(unsigned int reason, const struct arch_esf *esf)
{
	ARG_UNUSED(esf);

	if (reason == K_ERR_KERNEL_OOPS) {
		kAFL_hypercall(HYPERCALL_KAFL_KASAN, 0);
	} else {
		kAFL_hypercall(HYPERCALL_KAFL_PANIC, 0);
	}

	k_fatal_halt(reason);
}

int main(void)
{
	hprintf("kAFL Hello World! %s\n\n", CONFIG_BOARD);

	agent_init();
	agent_run();
	return 0;
}
