#########################################################################################################
# Makefile
#
# Written: Wally's team (https://github.com/openhwfoundation/cvw/commits/main/examples/C/hello/Makefile)
# Modified: Giovanni Sirtori <gs86@rice.edu> (HYDRA integration), 27 Sep 2026
# Modified: bjw8 <bjw8@rice.edu> (Mode E 2D pooling on LeNet-5 layers), 10 Nov 2026
#
# Description: C code to benchmark integrated HYDRA Mode E 2D pooling vs baseline SW on the
#              pooling layers of a trained LeNet-5 (data in lenet_data.h, from lenet/train_export.py).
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

# Usage: make [compile, clean] [T=...] [S=...] [O=...] [OP=...] [DUMP=...]
# Examples:
#	make
#	make OP="MAX AVG" S="CICD WICD WIWD"
#	make DUMP=1		(also print HYDRA's pool1 output, for plot_lenet.py)
#	make clean
# Defaults:
#	T=hydra
#	S=WICD
#	O=-O3_-funroll-loops
#	OP=MAX (MAX or AVG)
#	DUMP=0
# The window is fixed at 2x2 (LeNet-5): POOL_SIZE=2 in C and HYDRA_POOL_SIZE=2 in the RTL.

# NOTE: for multiple compiler optimization args, concatenate them with '_'
#		like shown in example above


# Paths: Wally's bare-metal C runtime (crt.S, syscalls.c, linker script), its helper tools,
# and the folder that collects one simulation log per configuration
WALLY_DIR	= ../../wally/examples/C
# Pre-build the memfile here: elf2hex fails when Questa runs it (Questa's libstdc++ is too old)
WALLY_BIN	= ../../wally/bin
OUT_DIR		= ./log

# Defaults for the sweep variables (each may hold several space-separated values).
# P is fixed: LeNet-5 pools 2x2, and hydra.c refuses any other window
T	?= hydra
S	?= WICD
O	?= -O3_-funroll-loops
OP	?= MAX
DUMP	?= 0
P	= 2


# M=1: memory-traffic build. Adds D$ counter reads and bus-monitor markers (-DPERF_MEM) and
#      enables the simulation-only AHB monitor (+define+HYDRA_BUSMON). Cycle counts from these
#      builds include the extra counter reads, so keep using M=0 runs for published speedups.
M	?= 0
ifeq ($(M),1)
	MEM_CFLAG	= -DPERF_MEM
	MEM_DEFINE	= +define+HYDRA_BUSMON
	MEM_SUFFIX	= __MEM
endif

.PHONY: all

# all: sweep every combination of S, O and OP. For each one it
#   1. converts '_' in O back to spaces (so one O value can hold several flags),
#   2. calls `make compile` with -DSTATE, -DPOOL_SIZE=2, -DOP and -DDUMP,
#   3. runs the ELF on Wally (rv32gc) in Questa with wsim, building the RTL with
#      HYDRA_POOL_SIZE=2 (and HYDRA_BUSMON when M=1), and saves the transcript in log/,
#   4. stops at the first failing simulation.
all:
	@mkdir -p $(OUT_DIR)
	@for t in $(T); do	\
		for s in $(S); do	\
			for o in $(O); do 	\
				for op in $(OP); do	\
					o_new=$${o//_/ };	\
					$(MAKE) --no-print-directory compile				\
						TARGET=$$t										\
						SFLAG="-DSTATE=$$s" 							\
						OFLAG="$$o_new"									\
						PFLAG="-DPOOL_SIZE=$(P) -DOP=$$op -DDUMP=$(DUMP)";	\
					echo "Running file '$$t.c' with S=$$s, O=$$o_new, OP=$$op, DUMP=$(DUMP)";	\
					wsim rv32gc --sim questa --elf $$t 					\
						--define "+define+HYDRA_POOL_SIZE=$(P) $(MEM_DEFINE)"			\
						> "$(OUT_DIR)/$${s}__$${o}__$${op}$(MEM_SUFFIX).log" || exit $$?;	\
					echo "Output saved to $(OUT_DIR)/$${s}__$${o}__$${op}$(MEM_SUFFIX).log";	\
				done; \
			done; \
		done; \
	done

# Flags for a single `make compile` (set by `all`, or derived from S/O/OP when run directly)
TARGET	?= 	$(T)
SFLAG	?= 	"-DSTATE=$(S)"
OFLAG	?= 	$(subst _, ,$(O))
PFLAG	?=	-DPOOL_SIZE=$(P) -DOP=$(OP) -DDUMP=$(DUMP)
# compile: build each target for Wally with the RISC-V GCC cross-compiler, then write the
# disassembly (.objdump), the memory image wsim loads (.memfile), and the function-address
# list Wally's testbench uses to label the trace (extractFunctionRadix.sh)
compile:
	@for t in $(TARGET); do	\
		echo ">>> Compiling file '$$t.c' with $(SFLAG), $(OFLAG), $(PFLAG)";	\
		riscv64-unknown-elf-gcc -o $$t -gdwarf-2							\
			$(SFLAG) $(MEM_CFLAG) $(OFLAG) $(PFLAG)												\
			-march=rv32gc_zba_zbb_zbs_zicbom -mabi=ilp32d -mcmodel=medany			\
			-nostdlib -static -lm -fno-tree-loop-distribute-patterns				\
			-T$(WALLY_DIR)/common/test.ld -I$(WALLY_DIR)/common						\
			$${t}.c $(WALLY_DIR)/common/crt.S $(WALLY_DIR)/common/syscalls.c -lgcc;	\
		riscv64-unknown-elf-objdump -S -d $$t > "$${t}.objdump";			\
		$(WALLY_BIN)/elf2hex $$t "$${t}.memfile";							\
		$(WALLY_BIN)/extractFunctionRadix.sh "$${t}.objdump";				\
	done

# Compiler flags: see ../modeE_decim/Makefile

# clean: remove the build outputs (logs in log/ are kept)
clean:
	@for t in $(T); do	\
		rm -f $$t $$t.objdump* $$t.memfile;	\
	done
