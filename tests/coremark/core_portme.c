/* What CoreMark needs from this core: seeds and a clock. Based on barebones/core_portme.c from
   https://github.com/eembc/coremark, Copyright 2018 EEMBC, Apache License 2.0, see LICENSE.md

   The core has no timer, so the program can't measure itself. The testbench does: it watches for the
   first instruction of start_time and of stop_time, and counts the clock cycles between them. That
   is why both are real functions that do nothing, and why CoreMark prints 0 ticks and complains that
   it ran for less than 10 seconds. */
#include "coremark.h"
#include "core_portme.h"

#if VALIDATION_RUN
volatile ee_s32 seed1_volatile = 0x3415;
volatile ee_s32 seed2_volatile = 0x3415;
volatile ee_s32 seed3_volatile = 0x66;
#endif
#if PERFORMANCE_RUN
volatile ee_s32 seed1_volatile = 0x0;
volatile ee_s32 seed2_volatile = 0x0;
volatile ee_s32 seed3_volatile = 0x66;
#endif
#if PROFILE_RUN
volatile ee_s32 seed1_volatile = 0x8;
volatile ee_s32 seed2_volatile = 0x8;
volatile ee_s32 seed3_volatile = 0x8;
#endif
volatile ee_s32 seed4_volatile = ITERATIONS;
volatile ee_s32 seed5_volatile = 0;

ee_u32 default_num_contexts = 1;

/* The asm keeps GCC from removing the call to an empty function */
void __attribute__((noinline)) start_time(void) { __asm__ volatile("" ::: "memory"); }
void __attribute__((noinline)) stop_time(void) { __asm__ volatile("" ::: "memory"); }

CORE_TICKS get_time(void) { return 0; }
secs_ret time_in_secs(CORE_TICKS ticks) { return ticks; }

void portable_init(core_portable *p, int *argc, char *argv[])
{
    (void)argc;
    (void)argv;
    p->portable_id = 1;
}

void portable_fini(core_portable *p) { p->portable_id = 0; }
