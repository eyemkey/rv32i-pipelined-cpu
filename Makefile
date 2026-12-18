# make lint            lint every module with -Wall
# make test            run every testbench and print a summary (add -j8 to build faster)
# make test-alu        run one testbench (tb_alu.sv)
# make wave-alu        run one testbench and open its waveform in GTKWave

BUILD   := build
PKGS    := rtl/common/rv32i_pkg.sv
TB_PKGS := tb/common/tb_pkg.sv
RTL     := $(filter-out $(PKGS),$(sort $(wildcard rtl/*/*.sv)))
TBS     := $(filter-out $(TB_PKGS),$(sort $(wildcard tb/*/tb_*.sv)))
TESTS   := $(patsubst tb_%,%,$(basename $(notdir $(TBS))))
INCS    := $(addprefix -I,$(sort $(dir $(RTL))))

.PHONY: lint test
.SECONDARY:

lint:
	@fail=0; for f in $(RTL); do \
	    m=$$(basename $$f .sv); top=$$m; extra=; \
	    if [ $$m = pc ]; then top=lint_pc; extra=tb/if/lint_pc.sv; fi; \
	    if verilator --lint-only -Wall --quiet-stats $(INCS) --top-module $$top $(PKGS) $$f $$extra; \
	    then echo "lint ok: $$m"; else echo "LINT FAILED: $$m"; fail=1; fi; \
	done; test $$fail -eq 0

# Only the RTL is linted with -Wall. Testbench warnings go to build/<module>/build.log.
$(BUILD)/%/sim: $(RTL) $(PKGS) $(TB_PKGS) $(TBS)
	@mkdir -p $(@D)
	@verilator --binary --timing --assert --trace -Wno-fatal $(INCS) --top-module tb_$* \
	    --Mdir $(@D) -o sim $(PKGS) $(TB_PKGS) $(filter %/tb_$*.sv,$(TBS)) \
	    > $(@D)/build.log 2>&1 || { cat $(@D)/build.log; exit 1; }

test-%: $(BUILD)/%/sim
	@cd $(BUILD)/$* && ./sim

wave-%: $(BUILD)/%/sim
	@cd $(BUILD)/$* && ./sim +trace && gtkwave waves.vcd

test: $(TESTS:%=$(BUILD)/%/sim)
	@pass=0; fail=0; \
	for t in $(TESTS); do \
	    if (cd $(BUILD)/$$t && ./sim); then pass=$$((pass+1)); \
	    else fail=$$((fail+1)); echo "FAILED $$t"; fi; \
	done; \
	echo "$$pass passed, $$fail failed"; test $$fail -eq 0
