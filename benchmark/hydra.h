//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra.h
//
// Author: Giovanni Sirtori <gs86@rice.edu>
//
// Description: Header for C codes targeting HYDRA.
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

#ifndef HYDRA_H
#define HYDRA_H
    #include <stdio.h>
    #include <stdint.h>
    #include <stddef.h>
    #include <inttypes.h>

    #define CACHE_LINE_BYTES 64 // from wally/config/rv32gc/config.vh

    // ------------------------------Memory map-------------------------------
    #define HYDRA_MMR_BASE      0x20000000UL
    #define HYDRA_SCRATCH_BASE  0x20010000UL
    #define UNCORE_RAM_BASE     0x80000000UL

    // MMR register file, laid out at HYDRA_MMR_BASE (see src/hydra/hydra_mmr.sv for the bit fields)
    typedef struct {
        volatile uint32_t CTRL;   // Offset 0x00
        volatile uint32_t SRC;    // Offset 0x04
        volatile uint32_t DST;    // Offset 0x08
        volatile uint32_t LEN;    // Offset 0x0C
        volatile uint32_t STATUS; // Offset 0x10
        volatile uint32_t COLS;   // Offset 0x14, Mode E 2D input row width W in words
    } hydra_regs_t;

    // Pointers to the MMR block, the scratchpad (HYDRA's output) and main RAM
    #define HYDRA_MMR ((hydra_regs_t *)HYDRA_MMR_BASE)
    #define HYDRA_SCRATCH ((volatile uint32_t *)HYDRA_SCRATCH_BASE)
    #define RAM   ((volatile uint32_t *)UNCORE_RAM_BASE)

    // -------------------------Control / status bits-------------------------
    // CTRL: [0] START, [3:1] MODE, [12:11] REDUCE_OP (Mode E), [13] POOL_2D (Mode E).
    // Mode C's [8:4] SCALE_SHIFT, [9] SIGNED_OUT and [10] ROUND_EN have no macros here
    #define HYDRA_MMR_CTRL_START   ( 0b1 << 0)
    #define HYDRA_MMR_CTRL_IDLE    (0b00 << 1)
    #define HYDRA_MMR_CTRL_MODEA   (0b01 << 1)
    #define HYDRA_MMR_CTRL_MODEB   (0b10 << 1)
    #define HYDRA_MMR_CTRL_MODEC   (0b11 << 1)
    #define HYDRA_MMR_CTRL_MODEE   (0b100 << 1)
    // Mode E reduction ops (signed); AVG = window sum >> log2(window size)
    #define HYDRA_MMR_CTRL_POOL_SUM (0b00 << 11)
    #define HYDRA_MMR_CTRL_POOL_MAX (0b01 << 11)
    #define HYDRA_MMR_CTRL_POOL_MIN (0b10 << 11)
    #define HYDRA_MMR_CTRL_POOL_AVG (0b11 << 11)
    #define HYDRA_MMR_CTRL_POOL_2D  ( 0b1 << 13) // Mode E: POOL_SIZE x POOL_SIZE windows over rows of COLS words
    // STATUS: DONE and ERROR are sticky until STATUS is written or a new START is accepted
    #define HYDRA_MMR_STATUS_DONE  ( 0b1 << 0)
    #define HYDRA_MMR_STATUS_ERROR ( 0b1 << 1)
    #define HYDRA_MMR_STATUS_BUSY  ( 0b1 << 2) // MMR writes are ignored while set

    // ----------------------------Mode B geometry----------------------------
    // Mode B transposes 8x16 blocks of words, so LEN must be a multiple of NUM_ELEMS (128)
    #define BLOCK_ROWS 8
    #define BLOCK_COLS 16
    #define NUM_ELEMS  (BLOCK_ROWS * BLOCK_COLS) // from src/hydra_pkg.sv
    // Mode E window size. The C value only sizes the software baseline and golden model; the
    // hardware window is fixed when the RTL is compiled
    #ifndef POOL_SIZE
        #define POOL_SIZE  4 // from src/hydra_pkg.sv; must match HYDRA_POOL_SIZE (see modeE/Makefile P=)
    #endif

    // -------------------------Performance counters--------------------------
    typedef struct {
        // One snapshot (or difference) of the counters read around a timed kernel
        uint64_t cycles;
        uint64_t instret;
        uint64_t icacheMiss;
        uint64_t dcacheMiss;
    #ifdef PERF_MEM // keep perf_t's layout unchanged otherwise, so published cycle counts reproduce
        uint64_t dcacheAccess;
        uint64_t dcacheStall;  // D$ miss cycles
    #endif
    } perf_t;

    // Use "memory" clobber as compiler barrier
    // Read a 64-bit counter. On RV32 the high half is read before and after the low half and
    // the read repeats if it changed, so a carry between the two reads cannot corrupt the value
    #if __riscv_xlen == 32
        #define READ_CSR64(hi, lo) ({                                                   \
            uint32_t _h1, _l, _h2;                                                      \
            do {                                                                        \
                asm volatile ("csrr %0, " #hi : "=r"(_h1) :: "memory");                 \
                asm volatile ("csrr %0, " #lo : "=r"(_l)  :: "memory");                 \
                asm volatile ("csrr %0, " #hi : "=r"(_h2) :: "memory");                 \
            } while (_h1 != _h2); /* protect from counter rolling over */               \
            ((uint64_t)_h1 << 32) | _l;                                                 \
        })
    // RV64: one csrr reads the whole counter
    #else
        #define READ_CSR64(hi, lo) ({                                                   \
            uint64_t _v;                                                                \
            asm volatile ("csrr %0, " #lo : "=r"(_v) :: "memory");                      \
            _v;                                                                         \
        })
    #endif

    // Machine-mode cycle and retired-instruction counters
    static inline uint64_t rd_cycle(void)   { return READ_CSR64(mcycleh,   mcycle);   }
    static inline uint64_t rd_instret(void) { return READ_CSR64(minstreth, minstret); }
    // HPM counter index from wally/src/privileged/csrc.sv
    static inline uint64_t rd_icacheMiss(void) { return READ_CSR64(mhpmcounter17h, mhpmcounter17); }
    static inline uint64_t rd_dcacheMiss(void) { return READ_CSR64(mhpmcounter14h, mhpmcounter14); }
    static inline uint64_t rd_dcacheAccess(void) { return READ_CSR64(mhpmcounter13h, mhpmcounter13); }
    static inline uint64_t rd_dcacheStall(void)  { return READ_CSR64(mhpmcounter15h, mhpmcounter15); }

    // PERF_MEM (make M=1): read the extra D$ counters and emit bus-monitor markers.
    // Off by default, because the extra CSR reads change the timed cycle counts.
    // BUSMON_MARK writes an id to an unused MMR offset; the simulation-only bus monitor
    // (src/hydra/hydra_busmon.sv, +define+HYDRA_BUSMON) prints its counters on that write.
    #ifdef PERF_MEM
        #define BUSMON_MARK(id) (*(volatile uint32_t *)(HYDRA_MMR_BASE + 0x18) = (uint32_t)(id))
    #else
        #define BUSMON_MARK(id) ((void)0)
    #endif

    // Keep cycle reads innermost
    // Snapshot at the start of a timed window. The extra counters are read first so the cycle
    // counter brackets as little as possible
    static inline perf_t perf_begin(void) {
        perf_t p = {
            // .icacheMiss = rd_icacheMiss(),
        #ifdef PERF_MEM
            .dcacheAccess = rd_dcacheAccess(),
            .dcacheMiss   = rd_dcacheMiss(),
            .dcacheStall  = rd_dcacheStall(),
        #endif
            .instret    = rd_instret(),
            .cycles     = rd_cycle(),
        };
        return p;
    }
    // Snapshot at the end of a timed window: cycles first, for the same reason
    static inline perf_t perf_end(void) {
        perf_t p = {
            .cycles     = rd_cycle(),
            .instret    = rd_instret(),
            // .icacheMiss = rd_icacheMiss(),
        #ifdef PERF_MEM
            .dcacheMiss   = rd_dcacheMiss(),
            .dcacheAccess = rd_dcacheAccess(),
            .dcacheStall  = rd_dcacheStall(),
        #endif
        };
        return p;
    }
    // Counter differences t1 - t0 (the cost of the code between the two snapshots)
    static inline perf_t perf_delta(perf_t t1, perf_t t0) {
        perf_t d = {
            .cycles     = t1.cycles - t0.cycles,
            .instret    = t1.instret - t0.instret,
            // .icacheMiss = t1.icacheMiss - t0.icacheMiss,
        #ifdef PERF_MEM
            .dcacheMiss   = t1.dcacheMiss   - t0.dcacheMiss,
            .dcacheAccess = t1.dcacheAccess - t0.dcacheAccess,
            .dcacheStall  = t1.dcacheStall  - t0.dcacheStall,
        #endif
        };
        return d;
    }

    // One parseable line per kernel, for summarize_mem.py
    static inline void print_perf_mem(const char *who, uint32_t len, perf_t p) {
    #ifdef PERF_MEM
        printf("MEM %s len=%" PRIu32 ": instr=%" PRIu64 " dacc=%" PRIu64 " dmiss=%" PRIu64
               " dstall=%" PRIu64 "\n\r", who, len, p.instret, p.dcacheAccess, p.dcacheMiss,
               p.dcacheStall);
    #else
        (void)who; (void)len; (void)p;
    #endif
    }


    // -------------------------Cache Management-------------------------
    // Zicbom CBO.CLEAN writes back (if dirty) one D$ line and keeps it resident
    static inline void dcache_clean(const void *p, size_t bytes) {
        uintptr_t a   = (uintptr_t)p & ~(uintptr_t)(CACHE_LINE_BYTES - 1);
        uintptr_t end = (uintptr_t)p + bytes;
        for (; a < end; a += CACHE_LINE_BYTES )
            asm volatile ("cbo.clean (%0)" :: "r"(a) : "memory");
    }
    // Zicbom CBO.FLUSH writes back (if dirty) and invalidate one D$ line 
    static inline void dcache_flush(const void *p, size_t bytes) {
        uintptr_t a   = (uintptr_t)p & ~(uintptr_t)(CACHE_LINE_BYTES - 1);
        uintptr_t end = (uintptr_t)p + bytes;
        for (; a < end; a += CACHE_LINE_BYTES )
            asm volatile ("cbo.flush (%0)" :: "r"(a) : "memory");
    }
    // In Wally, FENCE.I invalidates I$ but only clean D$ (from wally/src/ieu/controller.sv)
    static inline void icache_invalidate(void) {
        asm volatile ("fence.i" ::: "memory");
    }
#endif
