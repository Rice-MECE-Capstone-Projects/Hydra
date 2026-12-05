//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra.c
//
// Author: Giovanni Sirtori <gs86@rice.edu>
// Modified: bjw8 <bjw8@rice.edu> (Mode E max-pooling), 18 Oct 2026
//
// Description: C code to benchmark HYDRA's Mode E (signed max-pooling) integration in Wally.
//
// A component of the HYDRA project.
// https://github.com/Rice-MECE-Capstone-Projects/Hydra
//
// Copyright (C) 2025-26 Rice University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// Licensed under the Solderpad Hardware License v 2.1 (the “License”); you may not use this file
// except in compliance with the License, or, at your option, the Apache License version 2.0. You
// may obtain a copy of the License at
//
// https://solderpad.org/licenses/SHL-2.1/
//
// Unless required by applicable law or agreed to in writing, any work distributed under the
// License is distributed on an “AS IS” BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
// either express or implied. See the License for the specific language governing permissions
// and limitations under the License.
//////////////////////////////////////////////////////////////////////////////////////////////////

// Please note (from wally/examples/C/hello/hello.c):
    // The Wally team has modified the Berkeley syscalls.c (in wally/examples/C/common)
    // to printf via UART rather than the syscall interface. It assumes the
    // PC16550-compatible UART is at the default SiFive address of 0x10000000.
    // Note that there seem to be some discrepancies between the UART and Spike
    // such that using \n\r for new lines works best.

//  Run with:
//      make T=hydra [S=...] [B=...] [O=...]
//  Examples:
//	    make T=hydra B=1-1
//	    make T=hydra O="-O2 -O3" B=1-20 S="WICD WIWD"
//  Defaults:
//  	S=WICD
//  	B=1-MAX_BLOCKS
//  	O=-O3_-funroll-loops
//  Valid B values: [1, MAX_BLOCKS]
//  Valid S values: CICD, WICD, WIWD

#include "../hydra.h"
#include <stdlib.h>

// Print trap info instead of hanging silently on an unexpected exception
uintptr_t handle_trap(uintptr_t cause, uintptr_t epc, uintptr_t regs[32]) {
    uintptr_t tval;
    (void)regs;
    asm volatile ("csrr %0, mtval" : "=r"(tval));
    printf("[TRAP] mcause=0x%08" PRIxPTR " mepc=0x%08" PRIxPTR
           " mtval=0x%08" PRIxPTR "\n\r", cause, epc, tval);
    exit(128);
}


// -------------------------Benchmark configuration-------------------------
// NOTE: Avoid sweeping MAX_BLOCKS, because it changes the distance between
//       src and dst in the cache. This changes their cache-set mapping and
//       can cause write-back fluctuations that distort the measured speedup.
//       Instead, sweep BENCH_BLOCKS using the provided Makefile.
#define MAX_BLOCKS       64 // default
// Buffer capacity in words, the poison fill value, and the seed of the input pattern
#define MAX_LEN          (NUM_ELEMS * MAX_BLOCKS)
#define POISON           0xDEADBEEFu
#define SEED             0x1234ABCDu

// Sweep range, in 128-word blocks: one data point per block count in [MIN_BLOCKS, BENCH_BLOCKS]
#ifndef MIN_BLOCKS
    #define MIN_BLOCKS 1
#endif
#ifndef BENCH_BLOCKS
    #define BENCH_BLOCKS MAX_BLOCKS
#endif
#if (BENCH_BLOCKS < MIN_BLOCKS) || (BENCH_BLOCKS > MAX_BLOCKS)
    #error "BENCH_BLOCKS must be in [MIN_BLOCKS, MAX_BLOCKS]"
#endif

// CICD (Cold I$, Cold D$), WICD (Warm I$, Cold D$), WIWD (Warm I$, Warm D$)
#define CICD 0
#define WICD 1 // default
#define WIWD 2

// Cache regime for the timed runs, picked at compile time (-DSTATE=..., Makefile S=)
#ifndef STATE
    #define STATE WICD
#endif
#if (STATE != CICD) && (STATE != WICD) && (STATE != WIWD)
    #error "STATE must be in list {CICD, WICD, WIWD}"
#endif
// Printable names, indexed by STATE
static const char *const STATE_NAME[] = { "CICD", "WICD", "WIWD" };

// Line-aligned buffers in cacheable main RAM
static uint32_t src_buf[MAX_LEN] __attribute__((aligned(CACHE_LINE_BYTES)));
static uint32_t dst_sw [MAX_LEN] __attribute__((aligned(CACHE_LINE_BYTES)));

// -------------------------Buffer preparation (never timed)-------------------------
// Pseudo-random source pattern (32-bit LCG); about half the words are negative as int32,
// which exercises the signed compare
static void init_src(uint32_t len) {
    uint32_t x = SEED;
    for (uint32_t i = 0; i < len; i++) {
        x = x * 1664525u + 1013904223u;
        src_buf[i] = x;
    }
}
// Fill both output buffers with POISON first, so stale data from an earlier run cannot pass
static void poison_dst_sw(uint32_t len) {
    for (uint32_t i = 0; i < len; i++)
        dst_sw[i] = POISON;
}
static void poison_scratch(uint32_t len) {
    for (uint32_t i = 0; i < len; i++)
        HYDRA_SCRATCH[i] = POISON;
}

// Cache management block
static void cache_mgmt(uint32_t len) {
    #if STATE == CICD // Flush both I$ and D$
        icache_invalidate();
        dcache_flush(src_buf, len * sizeof(uint32_t));
        dcache_flush(dst_sw,  len * sizeof(uint32_t));
    #elif STATE == WICD // Flush D$ only
        dcache_flush(src_buf, len * sizeof(uint32_t));
        dcache_flush(dst_sw,  len * sizeof(uint32_t));
    #elif STATE == WIWD // Don't flush either, but write back D$
        dcache_clean(src_buf, len * sizeof(uint32_t));
        dcache_clean(dst_sw,  len * sizeof(uint32_t));
    #else
        #error "No valid STATE selected. Please select among CICD, WICD, WIWD and try again."
    #endif
}

// -------------------------Timed kernels-------------------------
// HYDRA offload end to end: MMR programming + launch + transfer + completion poll
__attribute__((noipa))
uint32_t hydra_modeE_max(uint32_t src, uint32_t dst, uint32_t len, perf_t *out) {
    uint32_t status;
    perf_t   t0, t1;

    // 1. Program memory addresses and transfer size
    t0 = perf_begin(); // start of the timed window
    BUSMON_MARK(1); // PERF_MEM only: bus-monitor window start
    HYDRA_MMR->SRC  = src;
    HYDRA_MMR->DST  = dst;
    HYDRA_MMR->LEN  = len;

    // 2. Program ctrl settings and start HYDRA
    HYDRA_MMR->CTRL = HYDRA_MMR_CTRL_START | HYDRA_MMR_CTRL_MODEE | HYDRA_MMR_CTRL_POOL_MAX;

    // 3. Poll status register until done bit is set
    do {
        status = HYDRA_MMR->STATUS;
    } while (!(status & (HYDRA_MMR_STATUS_DONE | HYDRA_MMR_STATUS_ERROR)));
    BUSMON_MARK(2); // PERF_MEM only: bus-monitor window end
    t1 = perf_end();

    // 4. Clear error and done register after completion
    HYDRA_MMR->STATUS = 0;

    *out = perf_delta(t1, t0);
    return ((status & HYDRA_MMR_STATUS_ERROR) ? 1 : 0);
}

// Software Baseline: signed max-pooling over consecutive groups of POOL_SIZE words
__attribute__((noipa))
void modeE_max_software(const uint32_t *restrict src, uint32_t *restrict dst,
                        uint32_t len, perf_t *out) {
    perf_t t0, t1;

    t0 = perf_begin();
    BUSMON_MARK(3); // PERF_MEM only: bus-monitor window start
    // One output per window: keep the largest signed word of src[i .. i+POOL_SIZE-1]
    for (uint32_t i = 0; i < len; i += POOL_SIZE) {
        uint32_t max = src[i];
        for (uint32_t j = 1; j < POOL_SIZE; j++)
            if ((int32_t)src[i + j] > (int32_t)max)
                max = src[i + j];
        dst[i / POOL_SIZE] = max;
    }
    BUSMON_MARK(4); // PERF_MEM only: bus-monitor window end
    t1 = perf_end();

    *out = perf_delta(t1, t0);
}

// Compute the fixed cost of measurements
__attribute__((noipa))
void measure_overhead(perf_t *out) {
    perf_t t0 = perf_begin();
    perf_t t1 = perf_end();
    *out = perf_delta(t1, t0);
}

// -------------------------Non-Timed kernels: Verification-------------------------
// Expected value of output word out_idx, recomputed from src_buf (same rule as the kernel)
static inline uint32_t golden_e_max(uint32_t out_idx) {
    uint32_t first = out_idx * POOL_SIZE;
    uint32_t max   = src_buf[first];
    for (uint32_t i = 1; i < POOL_SIZE; i++)
        if ((int32_t)src_buf[first + i] > (int32_t)max)
            max = src_buf[first + i];
    return max;
}

// Returns the first mismatching output index + 1, or 0 if the pooling is correct
static uint32_t verify(const volatile uint32_t *dst, uint32_t out_len) {
    for (uint32_t i = 0; i < out_len; i++)
        if (dst[i] != golden_e_max(i))
            return (i + 1);
    return 0;
}
// Print the failing output with the input index where its window starts
static void report_mismatch(const char *who, const volatile uint32_t *dst, uint32_t idx) {
    printf("[FAIL] %s mismatch at output index %" PRIu32 " (input group starts at %" PRIu32 "): "
           "got=0x%08" PRIx32 " expected=0x%08" PRIx32 "\n\r",
           who, idx, idx * POOL_SIZE, dst[idx], golden_e_max(idx));
}

// -------------------------One data point-------------------------
static uint32_t run_point(uint32_t len) {
    uint32_t src_addr = (uint32_t)src_buf;
    // Each window of POOL_SIZE input words produces one output word
    uint32_t out_len  = len / POOL_SIZE;
    perf_t  hw, sw, discard;
    uint32_t bad;

    printf("STARTING BENCHMARK WITH %" PRIu32 " INPUT ELEMENTS\n\r", len);

    #if (STATE == WIWD) || (STATE == WICD)
        // 0. Warm-up Caches: train I$/D$ and branch predictor on both paths, but discard results
        init_src(len);
        if (hydra_modeE_max(src_addr, HYDRA_SCRATCH_BASE, len, &discard)) {
            printf("[FAIL] HYDRA reported ERROR during warm-up (len=%" PRIu32 ")\n\r", len);
            return 1;
        }
        modeE_max_software(src_buf, dst_sw, len, &discard);
    #endif

    // 1. Timed HYDRA run, then verify its scratchpad output
    init_src(len);
    poison_scratch(out_len);
    cache_mgmt(len);  // set the cache regime last, just before the timed call
    if (hydra_modeE_max(src_addr, HYDRA_SCRATCH_BASE, len, &hw)) {  // nonzero = HYDRA set STATUS.ERROR
        printf("[FAIL] HYDRA reported ERROR (len=%" PRIu32 ")\n\r", len);
        return 1;
    }
    else if ((bad = verify(HYDRA_SCRATCH, out_len))) {
        report_mismatch("HYDRA", HYDRA_SCRATCH, bad - 1);
        return 1;
    }
    // HYDRA's output matched the golden model
    printf("HYDRA TRANSFER SUCCESSFUL\n\r");

    // 2. Timed software run, then verify its RAM output
    init_src(len);
    poison_dst_sw(out_len);
    cache_mgmt(len);  // same regime for the software run
    modeE_max_software(src_buf, dst_sw, len, &sw);
    if ((bad = verify(dst_sw, out_len))) {
        report_mismatch("SOFTWARE", dst_sw, bad - 1);
        return 1;
    }

    // 3. Report after both measurements are captured
    // Speedup = SW / HYDRA cycles, as fixed point (this printf has no %f)
    uint64_t speedup_x100 = (sw.cycles * 100 + hw.cycles / 2) / hw.cycles;
    printf("len = %" PRIu32 ": HYDRA = %" PRIu64 " cyc, %" PRIu64 " instr | SW = %" PRIu64 " cyc %" PRIu64 " instr \r",
            len, hw.cycles, hw.instret, sw.cycles, sw.instret);
    printf("len = %" PRIu32 ": SPEEDUP = %" PRIu64 ".%02" PRIu64 "X\n\r",
            len, speedup_x100 / 100, speedup_x100 % 100);
    // Memory-traffic lines for summarize_mem.py (printed only in M=1 builds)
    print_perf_mem("HYDRA", len, hw);
    print_perf_mem("SW", len, sw);

    return 0;
}

// -------------------------Main-------------------------
int main(void) {
    perf_t ovh;

    // Measure the cost of a perf_begin()/perf_end() pair; it is reported, not subtracted
    measure_overhead(&ovh); // warm-up call
    measure_overhead(&ovh); // measured call

    printf("\n\r-------------------------HYDRA MODE E MAX-POOL CHARACTERIZATION (%s, blocks %"PRIu32":%" PRIu32 ")-------------------------\r",
            STATE_NAME[STATE], MIN_BLOCKS, BENCH_BLOCKS);
    printf("\t\t\t\t\t\t\t counter overhead: %" PRIu64 " cyc, %" PRIu64 " inst\n\r", ovh.cycles, ovh.instret);

    // One data point per block count; stop at the first failure
    for (uint32_t b = MIN_BLOCKS; b <= BENCH_BLOCKS; b++)
        if (run_point(NUM_ELEMS * b)) return 1;

    printf("DONE\n\r");
    return 0;
}
