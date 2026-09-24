PYTHON ?= python3
VERILATOR ?= verilator
.PHONY: test vectors rtl-test check clean workloads power-tb evidence lint

test:
	$(PYTHON) -m unittest discover -s tests -v
vectors:
	$(PYTHON) scripts/generate_vectors.py
rtl-test: vectors
	$(PYTHON) scripts/run_rtl.py --verilator $(VERILATOR)
check: test rtl-test
workloads:
	$(PYTHON) scripts/generate_workloads.py
	$(PYTHON) scripts/activity_summary.py
power-tb: workloads
	$(PYTHON) scripts/test_power_tb.py --verilator $(VERILATOR)
	$(PYTHON) scripts/test_power_tb.py --target mac --verilator $(VERILATOR)
evidence:
	$(PYTHON) scripts/evidence.py
lint:
	$(PYTHON) scripts/lint_slang.py
clean:
	rm -rf build
