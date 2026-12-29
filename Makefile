# make lint            lint every module with -Wall
# make test            run every testbench and print a summary (add -j8 to build faster)
# make test-alu        run one testbench (tb_alu.sv)
# make wave-alu        run one testbench and open its waveform in GTKWave
# make wave-rv32i_core PROGRAM=load_use    the same for one program on the core
# make spike           run every program on the core and on Spike, compare each instruction
# make arch-test ARCH_TEST=folder    the same for the official architecture tests, see below
# make load PROGRAM=fpga_hello    send a program to the board over USB, no new bitstream (SW0 up first)
# make bitstream       build build/fpga/hello.bit for the Nexys A7 (needs Vivado on the PATH)
# make bitstream-150   the same at 150 MHz: build/fpga_150/cpu_150.bit (about 15 minutes)
# make program BIT=build/fpga/hello.bit    put a bitstream on the board (gone when it loses power)
# make coremark        run CoreMark on the simulated core and print CoreMark/MHz
# make random          the same for new random programs (COUNT=1000 FIRST=1 sets how many and which)

BUILD   := build
PKGS    := rtl/common/rv32i_pkg.sv
TB_PKGS := tb/common/tb_pkg.sv
RTL     := $(filter-out $(PKGS),$(sort $(wildcard rtl/*/*.sv)))
TBS     := $(filter-out $(TB_PKGS),$(sort $(wildcard tb/*/tb_*.sv)))
TESTS   := $(patsubst tb_%,%,$(basename $(notdir $(TBS))))
INCS    := $(addprefix -I,$(sort $(dir $(RTL))))
TB_SRC  := $(wildcard tb/*/*.sv)
# Models of the two Xilinx parts in board_top. Vivado has the real ones
XILINX_MODELS := tb/fpga/MMCME2_BASE.sv tb/fpga/BUFG.sv

# Programs that run on the core: hazard programs, the official RV32I tests, and C programs.
# Two official tests need features this core leaves out: fence_i writes its own instructions (IMEM is
# read-only) and ma_data uses misaligned loads and stores.
HAZARDS  := $(sort $(basename $(notdir $(wildcard tests/hazards/*.S))))
OFFICIAL := $(filter-out fence_i ma_data,$(sort $(basename $(notdir $(wildcard tests/riscv-tests/isa/rv32ui/*.S)))))
C_TESTS  := $(sort $(basename $(notdir $(wildcard tests/c/*.c))))
PROGRAMS := $(HAZARDS) $(OFFICIAL:%=rv32ui_%) $(C_TESTS:%=c_O2_%) $(C_TESTS:%=c_O0_%)
CC       := riscv64-unknown-elf-gcc
CFLAGS   := -march=rv32i -mabi=ilp32 -mno-relax -nostdlib -nostartfiles -static -Wl,-n \
            -T tests/common/link.ld

.PHONY: lint test programs spike random arch-test bitstream bitstream-150 program load coremark FORCE
.SECONDARY:

lint:
	@fail=0; for f in $(RTL); do \
	    m=$$(basename $$f .sv); top=$$m; extra=; \
	    if [ $$m = pc ]; then top=lint_pc; extra=tb/if/lint_pc.sv; fi; \
	    if [ $$m = board_top ]; then extra="--timing $(XILINX_MODELS)"; fi; \
	    if verilator --lint-only -Wall --quiet-stats $(INCS) --top-module $$top $(PKGS) $$f $$extra; \
	    then echo "lint ok: $$m"; else echo "LINT FAILED: $$m"; fail=1; fi; \
	done; test $$fail -eq 0

# Only the RTL is linted with -Wall. Testbench warnings go to build/<module>/build.log.
$(BUILD)/%/sim: $(RTL) $(PKGS) $(TB_SRC)
	@mkdir -p $(@D)
	@verilator --binary --timing --assert --trace -Wno-fatal $(INCS) -Itb/core -Itb/fpga --top-module tb_$* \
	    --Mdir $(@D) -o sim $(PKGS) $(TB_PKGS) $(filter %/tb_$*.sv,$(TBS)) \
	    > $(@D)/build.log 2>&1 || { cat $(@D)/build.log; exit 1; }

$(BUILD)/programs/%/program.elf: tests/hazards/%.S $(wildcard tests/common/*) scripts/elf2mem.py
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -Itests/common $< -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

$(BUILD)/programs/rv32ui_%/program.elf: tests/riscv-tests/isa/rv32ui/%.S $(wildcard tests/common/*) scripts/elf2mem.py
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -Itests/riscv-tests/isa/macros/scalar -Itests/common $< -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

# Each C program is built twice, because optimized and unoptimized code look very different
C_FILES := tests/common/start.S tests/common/memory.c
$(BUILD)/programs/c_O0_%/program.elf: tests/c/%.c $(wildcard tests/common/*) scripts/elf2mem.py
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -O0 -ffreestanding -Wall -Wextra $(C_FILES) $< -lgcc -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

$(BUILD)/programs/c_O2_%/program.elf: tests/c/%.c $(wildcard tests/common/*) scripts/elf2mem.py
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -O2 -ffreestanding -fno-tree-loop-distribute-patterns -Wall -Wextra $(C_FILES) $< -lgcc -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

# Programs for the board. They use the UART, so only the fpga_top testbench runs them
FPGA_PROGRAMS := $(patsubst tests/fpga/%.c,$(BUILD)/programs/fpga_%/program.elf,$(wildcard tests/fpga/*.c))
$(BUILD)/programs/fpga_%/program.elf: tests/fpga/%.c tests/fpga/uart.h $(wildcard tests/common/*) scripts/elf2mem.py
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -O2 -ffreestanding -Wall -Wextra $(C_FILES) $< -lgcc -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

test-fpga_top wave-fpga_top test-board_top wave-board_top test: $(FPGA_PROGRAMS)

# What load_program.py sends, saved to a file. tb_fpga_load plays it into the uart_rx pin
FPGA_PACKETS := $(FPGA_PROGRAMS:%/program.elf=%/packet.mem)
$(BUILD)/programs/%/packet.mem: $(BUILD)/programs/%/program.elf scripts/load_program.py
	@python3 scripts/load_program.py $(@D) --save $(@D)/packet.bin
	@od -An -v -tx1 $(@D)/packet.bin > $@

test-fpga_load wave-fpga_load test: $(FPGA_PACKETS)

PORT := /dev/ttyUSB1
load: $(BUILD)/programs/$(PROGRAM)/program.elf
	@python3 scripts/load_program.py $(BUILD)/programs/$(PROGRAM) --port $(PORT)

bitstream: $(BUILD)/programs/fpga_hello/program.elf
	@mkdir -p $(BUILD)/fpga
	@cp $(BUILD)/programs/fpga_hello/*.mem $(BUILD)/fpga/
	@cd $(BUILD)/fpga && vivado -mode batch -source ../../fpga/build.tcl > build.log || { tail -20 build.log; exit 1; }
	@grep '^RESULT' $(BUILD)/fpga/build.log

bitstream-150: $(BUILD)/programs/fpga_hello/program.elf
	@mkdir -p $(BUILD)/fpga_150
	@cp $(BUILD)/programs/fpga_hello/*.mem $(BUILD)/fpga_150/
	@cd $(BUILD)/fpga_150 && vivado -mode batch -source ../../fpga/build_150.tcl > build.log || { tail -20 build.log; exit 1; }
	@grep '^RESULT' $(BUILD)/fpga_150/build.log

BIT := $(BUILD)/fpga/hello.bit
program:
	@vivado -mode batch -nojournal -nolog -source fpga/program.tcl -tclargs $(BIT) | grep -E '^PROGRAMMED|^ERROR'

programs: $(PROGRAMS:%=$(BUILD)/programs/%/program.elf)
	@printf '%s\n' $(PROGRAMS) > $(BUILD)/programs/list.txt

test-rv32i_core wave-rv32i_core: programs

test-%: $(BUILD)/%/sim
	@cd $(BUILD)/$* && ./sim

spike: programs $(BUILD)/rv32i_core/sim
	@cd $(BUILD)/rv32i_core && ./sim +log > spike.txt || { cat spike.txt; exit 1; }
	@python3 scripts/compare_spike.py $(BUILD)/programs

# The official architecture tests are 7 MB, so they aren't copied here. ARCH_TEST is a clone of
# https://github.com/riscv/riscv-arch-test. The results here used commit
# 507ed843c2f345105b8cec89ed5a4838a0cc281c.
ARCH_TEST  ?= ../riscv-arch-test
ARCH_TESTS := $(sort $(basename $(notdir $(wildcard $(ARCH_TEST)/tests/rv32i/I/*.S))))

$(BUILD)/arch/%/program.elf: $(ARCH_TEST)/tests/rv32i/I/%.S $(wildcard tests/common/*) scripts/elf2mem.py
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -Itests/common $< -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

arch-test: $(ARCH_TESTS:%=$(BUILD)/arch/%/program.elf) $(BUILD)/rv32i_core/sim
	@test -n "$(ARCH_TESTS)" || { echo "no tests found in $(ARCH_TEST)"; exit 1; }
	@printf '%s\n' $(ARCH_TESTS) > $(BUILD)/arch/list.txt
	@cd $(BUILD)/rv32i_core && ./sim +log +programs=../arch > arch.txt || { cat arch.txt; exit 1; }
	@python3 scripts/compare_spike.py $(BUILD)/arch

# CoreMark, unmodified except for the port files (core_portme.*, ee_printf.c). It's from
# https://github.com/eembc/coremark, commit 96a71e474305e2ba177bcc5427a46f5429582bc8
COREMARK_FLAGS := -O2
ITERATIONS     := 10
COREMARK_SRC   := $(wildcard tests/coremark/*.c)
# Only written when the flags change, so other flags build the program again
COREMARK_SETTINGS := $(COREMARK_FLAGS), $(ITERATIONS) iterations
$(BUILD)/programs/coremark/settings.txt: FORCE
	@mkdir -p $(@D)
	@echo '$(COREMARK_SETTINGS)' | cmp -s - $@ || echo '$(COREMARK_SETTINGS)' > $@
FORCE:
$(BUILD)/programs/coremark/program.elf: $(BUILD)/programs/coremark/settings.txt $(COREMARK_SRC) $(wildcard tests/coremark/*.h) tests/fpga/uart.h \
    $(wildcard tests/common/*) scripts/elf2mem.py Makefile
	@mkdir -p $(@D)
	@cd tests/coremark && md5sum --quiet -c coremark.md5
	@$(CC) $(CFLAGS) $(COREMARK_FLAGS) -ffreestanding -fno-tree-loop-distribute-patterns -Itests/coremark \
	    -DITERATIONS=$(ITERATIONS) -DFLAGS_STR='"$(COREMARK_FLAGS)"' $(C_FILES) $(COREMARK_SRC) -lgcc -o $@
	@python3 scripts/elf2mem.py $@ $(@D)

$(BUILD)/bench/sim: $(RTL) $(PKGS) tb/bench/bench_rv32i_core.sv
	@mkdir -p $(@D)
	@verilator --binary --timing -O3 -CFLAGS -O2 -Wno-fatal $(INCS) --top-module bench_rv32i_core \
	    --Mdir $(@D) -o sim $(PKGS) tb/bench/bench_rv32i_core.sv > $(@D)/build.log 2>&1 \
	    || { cat $(@D)/build.log; exit 1; }

coremark: $(BUILD)/programs/coremark/program.elf $(BUILD)/bench/sim
	@python3 scripts/coremark.py $(BUILD)/programs/coremark $(BUILD)/bench/sim $(ITERATIONS)

COUNT := 1000
FIRST := 1
random: $(BUILD)/rv32i_core/sim
	@python3 scripts/run_random.py --count $(COUNT) --first $(FIRST)

wave-%: $(BUILD)/%/sim
	@cd $(BUILD)/$* && ./sim +trace $(if $(PROGRAM),+only=$(PROGRAM)) && gtkwave waves.vcd

test: programs $(TESTS:%=$(BUILD)/%/sim)
	@pass=0; fail=0; \
	for t in $(TESTS); do \
	    if (cd $(BUILD)/$$t && ./sim); then pass=$$((pass+1)); \
	    else fail=$$((fail+1)); echo "FAILED $$t"; fi; \
	done; \
	echo "$$pass passed, $$fail failed"; test $$fail -eq 0
