/*
 * Copyright 2022 Sergej Schumilo, Cornelius Aschermann
 * Copyright 2022 Intel Corporation
 * 
 * SPDX-License-Identifier: MIT
 */ 

#ifndef _KAFL_AGENT_LIB_H_
#define _KAFL_AGENT_LIB_H_

/******************************************************************************
 * High-level Harness API
 *****************************************************************************/

/*
 * One-time initialization function
 *
 * Called once after fuzzing handshake to check/initialize any dependencies
 */
VOID
EFIAPI
InitTestHarness (VOID);

/*
 * Execute on a single fuzzing input
 *
 * In persistent fuzzing, this is called many thousand times.
 * Any side-effects/context must be reset on re-entry.
 */
EFI_STATUS
EFIAPI
RunTestHarness (
		IN VOID  *TestBuffer,
		IN UINTN TestBufferSize
		);

/******************************************************************************
 * Low-level kAFL API
 *****************************************************************************/
#include <nyx_api.h>

#endif /* _KAFL_AGENT_LIB_H_ */
