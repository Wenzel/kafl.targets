/** @file
  kAFL harness for the Damn Vulnerable SMI Handler.

  At ReadyToBoot (after SmmReadyToLock, so every SMM protection is active) each
  kAFL payload becomes the data of an SMM communication buffer addressed to
  gDvshSmiHandlerGuid, and the SMI is raised through
  EFI_SMM_COMMUNICATION_PROTOCOL. Faults in SMM end in CpuDeadLoop(), which the
  kAFL edk2 patch turns into a PANIC hypercall.

  Copyright (C) 2024 Intel Corporation
  SPDX-License-Identifier: BSD-2-Clause-Patent
**/

#include <Uefi.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/MemoryAllocationLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Guid/EventGroup.h>
#include <Guid/PiSmmCommunicationRegionTable.h>
#include <Protocol/SmmCommunication.h>
#include <Guid/DvshSmiCommunication.h>
#ifdef DVSH_ASAN
#include <Library/Asan.h>
#endif

#include <nyx_api.h>

#define COMM_BUFFER_SIZE  0x1000

// The PI SMM communication region is the only non-SMRAM buffer SMM accepts
// once restricted memory access is on.
STATIC
EFI_SMM_COMMUNICATE_HEADER *
FindSmmCommRegion (
  VOID
  )
{
  EDKII_PI_SMM_COMMUNICATION_REGION_TABLE  *Table;
  EFI_MEMORY_DESCRIPTOR                    *Region;
  UINT32                                   Index;

  Table = NULL;
  if (EFI_ERROR (EfiGetSystemConfigurationTable (&gEdkiiPiSmmCommunicationRegionTableGuid, (VOID **)&Table)) || (Table == NULL)) {
    return NULL;
  }

  Region = (EFI_MEMORY_DESCRIPTOR *)(Table + 1);
  for (Index = 0; Index < Table->NumberOfEntries; Index++) {
    if ((Region->Type == EfiConventionalMemory) && (EFI_PAGES_TO_SIZE (Region->NumberOfPages) >= COMM_BUFFER_SIZE)) {
      return (EFI_SMM_COMMUNICATE_HEADER *)(UINTN)Region->PhysicalStart;
    }

    Region = (EFI_MEMORY_DESCRIPTOR *)((UINT8 *)Region + Table->DescriptorSize);
  }

  return NULL;
}

STATIC
VOID
EFIAPI
OnReadyToBoot (
  IN EFI_EVENT  Event,
  IN VOID       *Context
  )
{
  EFI_SMM_COMMUNICATION_PROTOCOL  *SmmCommunication;
  EFI_SMM_COMMUNICATE_HEADER      *CommBuffer;
  kAFL_payload                    *Payload;
  volatile host_config_t          HostConfig;
  volatile agent_config_t         AgentConfig;
  UINTN                           PayloadMaxSize;
  UINTN                           InputSize;
  UINTN                           CommBufferSize;

  gBS->CloseEvent (Event);

  if (EFI_ERROR (gBS->LocateProtocol (&gEfiSmmCommunicationProtocolGuid, NULL, (VOID **)&SmmCommunication))) {
    habort ("DVSH harness: no SmmCommunication protocol\n");
    return;
  }

  CommBuffer = FindSmmCommRegion ();
  if (CommBuffer == NULL) {
    habort ("DVSH harness: no SMM communication region\n");
    return;
  }

  CopyGuid (&CommBuffer->HeaderGuid, &gDvshSmiHandlerGuid);
  PayloadMaxSize = COMM_BUFFER_SIZE - OFFSET_OF (EFI_SMM_COMMUNICATE_HEADER, Data);

  kAFL_hypercall (HYPERCALL_KAFL_ACQUIRE, 0);
  kAFL_hypercall (HYPERCALL_KAFL_RELEASE, 0);

  kAFL_hypercall (HYPERCALL_KAFL_GET_HOST_CONFIG, (UINTN)&HostConfig);
  if ((HostConfig.host_magic != NYX_HOST_MAGIC) || (HostConfig.host_version != NYX_HOST_VERSION)) {
    habort ("DVSH harness: GET_HOST_CONFIG magic/version mismatch\n");
    return;
  }

  ZeroMem ((VOID *)&AgentConfig, sizeof (AgentConfig));
  AgentConfig.agent_magic           = NYX_AGENT_MAGIC;
  AgentConfig.agent_version         = NYX_AGENT_VERSION;
  AgentConfig.agent_non_reload_mode = 1;
  AgentConfig.coverage_bitmap_size  = HostConfig.bitmap_size;
  kAFL_hypercall (HYPERCALL_KAFL_SET_AGENT_CONFIG, (UINTN)&AgentConfig);
  kAFL_hypercall (HYPERCALL_KAFL_USER_SUBMIT_MODE, KAFL_MODE_64);

  Payload = AllocatePages (EFI_SIZE_TO_PAGES (HostConfig.payload_buffer_size));
  if (Payload == NULL) {
    habort ("DVSH harness: cannot allocate the payload buffer\n");
    return;
  }

  // On serial: run.sh checks that the boot reached the harness
  DEBUG ((DEBUG_INFO, "DVSH harness: CommBuffer at 0x%p, payload at 0x%p\n", CommBuffer, Payload));
  hprintf (
    "DVSH harness: payload at 0x%p, bitmap 0x%x, payload buffer 0x%x, worker %d\n",
    Payload,
    HostConfig.bitmap_size,
    HostConfig.payload_buffer_size,
    HostConfig.worker_id
    );
#ifdef DVSH_ASAN
  // Sanitizer reports only end the execution from here on, boot-time ones are logged
  AsanSetFuzzingActive (TRUE);
#endif
  // No SUBMIT_CR3: SMM runs on its own page tables, the IP range alone selects SMRAM
  kAFL_hypercall (HYPERCALL_KAFL_GET_PAYLOAD, (UINTN)Payload);

  while (TRUE) {
    kAFL_hypercall (HYPERCALL_KAFL_NEXT_PAYLOAD, 0);
    kAFL_hypercall (HYPERCALL_KAFL_ACQUIRE, 0);

    // Short inputs are zero-padded to one request, so every input reaches the handler.
    InputSize = MIN ((UINTN)Payload->size, PayloadMaxSize);
    CopyMem (CommBuffer->Data, Payload->data, InputSize);
    if (InputSize < sizeof (DVSH_SMI_REQUEST)) {
      ZeroMem (CommBuffer->Data + InputSize, sizeof (DVSH_SMI_REQUEST) - InputSize);
      InputSize = sizeof (DVSH_SMI_REQUEST);
    }

    CommBuffer->MessageLength = InputSize;
    CommBufferSize            = OFFSET_OF (EFI_SMM_COMMUNICATE_HEADER, Data) + InputSize;
    SmmCommunication->Communicate (SmmCommunication, CommBuffer, &CommBufferSize);

    kAFL_hypercall (HYPERCALL_KAFL_RELEASE, 0);
  }
}

EFI_STATUS
EFIAPI
DvshHarnessEntryPoint (
  IN EFI_HANDLE        ImageHandle,
  IN EFI_SYSTEM_TABLE  *SystemTable
  )
{
  EFI_EVENT  Event;

  return gBS->CreateEventEx (
                EVT_NOTIFY_SIGNAL,
                TPL_CALLBACK,
                OnReadyToBoot,
                NULL,
                &gEfiEventReadyToBootGuid,
                &Event
                );
}
