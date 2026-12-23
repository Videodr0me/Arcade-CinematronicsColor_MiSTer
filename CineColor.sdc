derive_pll_clocks
derive_clock_uncertainty

# Control and CCPU run at 50 MHz. The renderer runs at 125 MHz.
# FIFO pointers and control synchronizers cross the two clock groups.
set emu_clk_50     [get_clocks {FPGA_CLK2_50}]
set emu_clk_render [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}]

set_clock_groups -asynchronous \
	-group $emu_clk_50 \
	-group $emu_clk_render

# Bound Gray-coded pointer CDC paths to 80% of their source clock periods:
# 50 MHz (16 ns) for write and 125 MHz (6.4 ns) for read. set_net_delay
# remains effective across asynchronous clock groups in Quartus 17.
set_net_delay -max 16.000 \
	-from [get_registers {*|rasterizer_inst|wr_ptr_g[*]}] \
	-to   [get_registers {*|rasterizer_inst|wr_ptr_g_sync1[*]}]
set_net_delay -max 6.400 \
	-from [get_registers {*|rasterizer_inst|rd_ptr_g[*]}] \
	-to   [get_registers {*|rasterizer_inst|rd_ptr_g_sync1_src[*]}]

# Geometry is held from the mode commit through the source acknowledgement.
# Limit the payload paths to less than one 50 MHz capture clock.
set_net_delay -max 16.000 \
	-from [get_registers {*|video|mode_q.fb_*[*]}] \
	-to   [get_registers {*|video|geometry_src[*]}]

# Limit each quasi-static control path to 80% of the destination period.
# Video and OSD controls use 125 MHz. Profile feedback uses 50 MHz.
# Mode requests, OSD controls and profile selection require matching synchronized samples.
set_net_delay -max 6.400 \
	-from [get_registers {*|video|control_src_q.*}] \
	-to   [get_registers {*|video|control_meta.*}]
set_net_delay -max 6.400 \
	-from [get_registers {*|profile_control|resolved_settings.*}] \
	-to   [get_registers {*|framebuffer|osd_control_meta.*}]
set_net_delay -max 6.400 \
	-from [get_registers {*|status_guard|stored[*]}] \
	-to   [get_registers {*|framebuffer|osd_control_meta.*}]
set_net_delay -max 6.400 \
	-from [get_registers {*|video|slot_mask_rows_src_q*}] \
	-to   [get_registers {*|framebuffer|osd_control_meta.slot_mask_rows}]
set_net_delay -max 16.000 \
	-from [get_registers {emu|menu_resolution_q[*] emu|menu_freeze_q emu|menu_auto_resolution_q[*] emu|menu_auto_valid_q}] \
	-to   [get_registers {*|profile_control|mode_meta[*]}]
set_net_delay -max 16.000 \
	-from [get_registers {emu|menu_120hz_q}] \
	-to   [get_registers {*|profile_control|rate_meta}]
