# Common steps for linux-user/ projects

ifeq ($(EXAMPLES_ROOT),)
EXAMPLES_ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
endif
export EXAMPLES_ROOT

NYX_INCLUDE_PATH ?= $(EXAMPLES_ROOT)
LIBNYX_AGENT_ROOT ?= $(EXAMPLES_ROOT)/linux-user/libnyx_agent

