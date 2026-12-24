# SPDX-License-Identifier: Apache-2.0

cmake_minimum_required(VERSION 3.20.0)

find_package(Zephyr REQUIRED HINTS $ENV{ZEPHYR_BASE})
project(kafl_agent)

# One fuzzing target at a time: src/target_<APP>.c
set(APP test CACHE STRING "fuzzing target: test, json or fs")
target_sources(app PRIVATE src/main.c src/target_${APP}.c)
