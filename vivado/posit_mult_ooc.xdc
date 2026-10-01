create_clock -name clk -period 100.000 [get_ports clk]
set_clock_uncertainty 0.200 [get_clocks clk]

set_input_delay -clock clk -max 10.000 [get_ports {a[*] b[*] valid rst}]
set_input_delay -clock clk -min 0.000 [get_ports {a[*] b[*] valid rst}]

set_output_delay -clock clk -max 10.000 [get_ports {result[*] out_valid}]
set_output_delay -clock clk -min 0.000 [get_ports {result[*] out_valid}]