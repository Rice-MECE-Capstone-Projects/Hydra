#########################################################################################################
# Makefile
#
# Written: Wally's team (https://github.com/openhwfoundation/cvw/commits/main/examples/C/hello/Makefile)
# Modified: Giovanni Sirtori <gs86@rice.edu> (HYDRA integration), 27 Sep 2026
#
# Description: C code to benchmark integrated HYDRA vs baseline SW.
#
# A component of the HYDRA project.
# https://github.com/Rice-MECE-Capstone-Projects/Hydra
#
# Copyright (C) 2025-26 Rice University
#
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Licensed under the Solderpad Hardware License v 2.1 (the “License”); you may not use this file
# except in compliance with the License, or, at your option, the Apache License version 2.0. You
# may obtain a copy of the License at
#
# https://solderpad.org/licenses/SHL-2.1/
#
# Unless required by applicable law or agreed to in writing, any work distributed under the
# License is distributed on an “AS IS” BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
# either express or implied. See the License for the specific language governing permissions
# and limitations under the License.
#########################################################################################################

# Usage: make [compile, clean] [T=...] [S=...] [B=...] [O=...]
# Examples:
#	make T="hydra test"	O="-O2 -O3_-funroll-loops" B="5-20 40-40" S="CICD WICD WIWD"
# 	make compile T="test1 test2" O=-O1 B=32-64 S=WIWD
#	make clean T="hydra test"
# Defaults:
#	T=hydra
#	S=WICD
#	B=1-MAX_BLOCKS
#	O=-O3_-funroll-loops

# NOTE: 1. 	for multiple compiler optimization args, concatenate them with '_'
#			like shown in example above
#		2. 	'compile' recipe only accepts one argument each for O, B, S


# Paths: Wally's bare-metal C runtime (crt.S, syscalls.c, linker script), its helper tools,
# and the folder that collects one simulation log per configuration
WALLY_DIR	= ../../wally/examples/C
# Pre-build the memfile here: elf2hex fails when Questa runs it (Questa's libstdc++ is too old)
WALLY_BIN	= ../../wally/bin
OUT_DIR		= ./log

# Defaults for the sweep variables (each may hold several space-separated values)
T	?= hydra
S	?= WICD
B	?= 1-MAX_BLOCKS
O	?= -O3_-funroll-loops


.PHONY: all

# all: sweep every combination of the variables above. For each one it
#   1. converts '_' in O back to spaces (so one O value can hold several flags),
#   2. calls `make compile` with the matching -D flags (B=lo-hi becomes MIN_BLOCKS/BENCH_BLOCKS),
#   3. runs the ELF on Wally (rv32gc) in Questa with wsim, saving the transcript in log/,
#   4. stops at the first failing simulation.
all:
	@mkdir -p $(OUT_DIR)
	@for t in $(T); do	\
		for s in $(S); do	\
			for b in $(B); do	\
				for o in $(O); do 	\
					o_new=$${o//_/ };	\
					$(MAKE) --no-print-directory compile						\
						TARGET=$$t												\
						SFLAG="-DSTATE=$$s" 									\
						OFLAG="$$o_new"											\
						BFLAG="-DMIN_BLOCKS=$${b%%-*} -DBENCH_BLOCKS=$${b#*-}";	\
					echo "Running file '$$t.c' with S=$$s, B=$$b, O=$$o_new";	\
					wsim rv32gc --sim questa --elf $$t 							\
						> "$(OUT_DIR)/$${s}__$${b}__$${o}.log" || exit $$?;			\
					echo "Output saved to $(OUT_DIR)/$${s}__$${b}__$${o}.log";	\
				done; \
			done; \
		done; \
	done
	
# Flags for a single `make compile` (set by `all`, or derived from S/B/O when run directly)
TARGET	?= 	$(T)
SFLAG	?= 	"-DSTATE=$(S)"
BFLAG	?=	-DMIN_BLOCKS=$(word 1, $(subst -, ,$(B))) \
			-DBENCH_BLOCKS=$(word 2, $(subst -, ,$(B)))
OFLAG	?= 	$(subst _, ,$(O))
# compile: build each target for Wally with the RISC-V GCC cross-compiler, then write the
# disassembly (.objdump), the memory image wsim loads (.memfile), and the function-address
# list Wally's testbench uses to label the trace (extractFunctionRadix.sh)
compile:
	@for t in $(TARGET); do	\
		echo ">>> Compiling file '$$t.c' with $(SFLAG), $(BFLAG), $(OFLAG)";	\
		riscv64-unknown-elf-gcc -o $$t -gdwarf-2							\
			$(SFLAG) $(BFLAG) $(OFLAG) 												\
			-march=rv32gc_zba_zbb_zbs_zicbom -mabi=ilp32d -mcmodel=medany			\
			-nostdlib -static -lm -fno-tree-loop-distribute-patterns				\
			-T$(WALLY_DIR)/common/test.ld -I$(WALLY_DIR)/common						\
			$${t}.c $(WALLY_DIR)/common/crt.S $(WALLY_DIR)/common/syscalls.c -lgcc;	\
		riscv64-unknown-elf-objdump -S -d $$t > "$${t}.objdump";			\
		$(WALLY_BIN)/elf2hex $$t "$${t}.memfile";							\
		$(WALLY_BIN)/extractFunctionRadix.sh "$${t}.objdump";				\
	done
	
# Compiler flags:
#  -o $(TARGET) defines the name of the output file
#  -g generates debugging symbols for gdb
#  -O turns on basic optimization; -O3 turns on heavy optimization; omit for no optimization
#  -march=rv32gc_zba_zbb_zbs_zicbom -mabi=ilp32d -mcmodel=medany generates code for RV32GC plus the
#     Zba/Zbb/Zbs bit-manipulation and Zicbom cache-block (cbo.*) extensions, with doubles in FP registers
#  -static forces static linking (no dynamic shared libraries on bare metal)
#  -lm links the math library if necessary (when #include math.h)
#  -nostdlib avoids inserting standard startup files and default libraries
#     because we are using crt.s on bare metal
#  -fno-tree-loop-distribute-patterns turns replacing loops with memcpy/memset in the std library
#  -T specifies the linker file
#  -I specifies the include path (e.g. for util.h)
#  The last line defines the C files to compile.
#    crt.S is needed as our startup file to initialize the processor
#    syscalls.c implements printf through Wally's UART (see the note in hydra.c)
# other flags from riscv-tests makefiles that don't seem to be important
#	  -ffast-math -DPREALLOCATE=1 -std=gnu99
#     -fno-common -fno-builtin-printf -nostartfiles -lgcc

# clean: remove the build outputs (logs in log/ are kept)
clean:
	@for t in $(T); do	\
		rm -f $$t $$t.objdump* $$t.memfile;	\
	done
