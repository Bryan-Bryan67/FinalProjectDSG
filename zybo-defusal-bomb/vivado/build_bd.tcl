# ==============================================================================
# File        : build_bd.tcl
# Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb (100% Pure VHDL)
# Course      : Digital System Design (Module 7: Pure-PL IP Core & Block Design)
# Usage       : In Vivado Tcl Console:
#                 cd <path-to-zybo-defusal-bomb>
#                 source vivado/build_bd.tcl
# Note        : 100% Programmable Logic (VHDL + Vivado IP) — NO Zynq PS / NO C!
#               Flash directly to Zybo Z7-10 via Vivado Hardware Manager.
# ==============================================================================

set proj_name "zybo_defusal_bomb"
set proj_dir  "./vivado_proj"
set part_name "xc7z010clg400-1"

create_project $proj_name $proj_dir -part $part_name -force
set board_list [get_board_parts *zybo-z7-10* -quiet]
if {[llength $board_list] > 0} {
    set_property board_part [lindex $board_list 0] [current_project]
    puts "INFO: Selected board_part [lindex $board_list 0]"
} else {
    puts "WARNING: Digilent Zybo Z7-10 board files not found; using raw part $part_name."
}
set_property target_language VHDL [current_project]

# Add 100% Pure VHDL Design Sources
add_files -norecurse [list \
    ./rtl/pkg/bomb_pkg.vhd \
    ./rtl/ip_repo/input_cond_ip/input_conditioner.vhd \
    ./rtl/core/tick_gen.vhd \
    ./rtl/core/lfsr_rng.vhd \
    ./rtl/core/countdown_timer.vhd \
    ./rtl/core/rgb_pwm_ctrl.vhd \
    ./rtl/modules/mod_wires.vhd \
    ./rtl/modules/mod_button.vhd \
    ./rtl/modules/mod_simon.vhd \
    ./rtl/memory/morse_rom_bram.vhd \
    ./rtl/modules/mod_morse.vhd \
    ./rtl/memory/event_log_bram.vhd \
    ./rtl/core/master_bomb_fsm.vhd \
    ./rtl/core/bomb_top.vhd \
    ./rtl/core/zybo_bomb_standalone.vhd \
]

# Add Self-Checking VHDL Testbenches (Module 4)
add_files -fileset sim_1 -norecurse [list \
    ./sim/tb_input_conditioner.vhd \
    ./sim/tb_countdown_timer.vhd \
    ./sim/tb_mod_wires.vhd \
    ./sim/tb_bram_modules.vhd \
    ./sim/tb_bomb_top.vhd \
]

# Add Zybo Z7-10 Constraints (Module 6)
add_files -fileset constrs_1 -norecurse ./constraints/zybo_bomb.xdc
update_compile_order -fileset sources_1

# ------------------------------------------------------------------------------
# Create Pure-PL Vivado Block Design (Module 7: IP Integrator)
# ------------------------------------------------------------------------------
create_bd_design "design_1"

# 1. Clocking Wizard: 125 MHz Zybo sys_clk -> 50 MHz PL Master Clock
create_bd_cell -type ip -vlnv xilinx.com:ip:clk_wiz:6.0 clk_wiz_0
set_property -dict [list \
    CONFIG.PRIM_IN_FREQ {125.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {50.000} \
    CONFIG.USE_LOCKED {true} \
    CONFIG.USE_RESET {false} \
] [get_bd_cells clk_wiz_0]

# 2. Binary Counter: 50 MHz / 500,000 -> exact 100 Hz Strobe (10 ms)
create_bd_cell -type ip -vlnv xilinx.com:ip:c_counter_binary:12.0 c_counter_binary_0
set_property -dict [list \
    CONFIG.Output_Width {19} \
    CONFIG.Restrict_Count {true} \
    CONFIG.Final_Count_Value {7A11F} \
    CONFIG.Sync_Threshold_Output {true} \
    CONFIG.Threshold_Value {7A11F} \
    CONFIG.SCLR {true} \
] [get_bd_cells c_counter_binary_0]

# 3. Reset Logic: not(locked) for input_conditioner, not(locked) OR hold_rst for bomb_top
create_bd_cell -type ip -vlnv xilinx.com:ip:util_vector_logic:2.0 util_not_locked
set_property -dict [list CONFIG.C_SIZE {1} CONFIG.C_OPERATION {not}] [get_bd_cells util_not_locked]

create_bd_cell -type ip -vlnv xilinx.com:ip:util_vector_logic:2.0 util_or_rst
set_property -dict [list CONFIG.C_SIZE {1} CONFIG.C_OPERATION {or}] [get_bd_cells util_or_rst]

# 4. Add Custom VHDL Modules (or package input_conditioner via Tools -> Package IP)
create_bd_cell -type module -reference input_conditioner input_conditioner_0
create_bd_cell -type module -reference bomb_top bomb_top_0

# ------------------------------------------------------------------------------
# External Ports Matching constraints/zybo_bomb.xdc
# ------------------------------------------------------------------------------
create_bd_port -dir I -type clk -freq_hz 125000000 sys_clk
create_bd_port -dir I -from 3 -to 0 sw
create_bd_port -dir I -from 3 -to 0 btn
create_bd_port -dir O -from 3 -to 0 led
create_bd_port -dir O led6_r
create_bd_port -dir O led6_g
create_bd_port -dir O led6_b

connect_bd_net [get_bd_ports sys_clk] [get_bd_pins clk_wiz_0/clk_in1]

# 50 MHz Master Clock
connect_bd_net [get_bd_pins clk_wiz_0/clk_out1] \
    [get_bd_pins c_counter_binary_0/CLK] \
    [get_bd_pins input_conditioner_0/clk] \
    [get_bd_pins bomb_top_0/clk]

# Reset Tree
connect_bd_net [get_bd_pins clk_wiz_0/locked] [get_bd_pins util_not_locked/Op1]
connect_bd_net [get_bd_pins util_not_locked/Res] \
    [get_bd_pins c_counter_binary_0/SCLR] \
    [get_bd_pins input_conditioner_0/rst] \
    [get_bd_pins util_or_rst/Op1]
connect_bd_net [get_bd_pins input_conditioner_0/hold_rst] [get_bd_pins util_or_rst/Op2]
connect_bd_net [get_bd_pins util_or_rst/Res] [get_bd_pins bomb_top_0/rst]

# 100 Hz Strobe
connect_bd_net [get_bd_pins c_counter_binary_0/THRESH0] \
    [get_bd_pins input_conditioner_0/tick_100hz] \
    [get_bd_pins bomb_top_0/tick_100hz]

# Physical Switches & Buttons -> input_conditioner -> bomb_top
connect_bd_net [get_bd_ports sw]  [get_bd_pins input_conditioner_0/sw_raw]
connect_bd_net [get_bd_ports btn] [get_bd_pins input_conditioner_0/btn_raw]

connect_bd_net [get_bd_pins input_conditioner_0/btn_level] [get_bd_pins bomb_top_0/btn_level]
connect_bd_net [get_bd_pins input_conditioner_0/btn_rise]  [get_bd_pins bomb_top_0/btn_rise]
connect_bd_net [get_bd_pins input_conditioner_0/btn_fall]  [get_bd_pins bomb_top_0/btn_fall]
connect_bd_net [get_bd_pins input_conditioner_0/sw_level]  [get_bd_pins bomb_top_0/sw_level]
connect_bd_net [get_bd_pins input_conditioner_0/sw_change] [get_bd_pins bomb_top_0/sw_change]

# bomb_top LEDs -> Zybo Z7-10 Onboard LEDs
connect_bd_net [get_bd_pins bomb_top_0/led]    [get_bd_ports led]
connect_bd_net [get_bd_pins bomb_top_0/led6_r] [get_bd_ports led6_r]
connect_bd_net [get_bd_pins bomb_top_0/led6_g] [get_bd_ports led6_g]
connect_bd_net [get_bd_pins bomb_top_0/led6_b] [get_bd_ports led6_b]

# Validate, Save & Generate VHDL Wrapper
regenerate_bd_layout
validate_bd_design
save_bd_design

make_wrapper -files [get_files $proj_dir/$proj_name.srcs/sources_1/bd/design_1/design_1.bd] -top
add_files -norecurse $proj_dir/$proj_name.gen/sources_1/bd/design_1/hdl/design_1_wrapper.vhd
set_property top design_1_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts "=================================================================="
puts "SUCCESS: 100% Pure-VHDL Vivado Block Design 'design_1' validated!"
puts "Next: Click 'Generate Bitstream' -> Hardware Manager -> Program Zybo Z7-10!"
puts "=================================================================="
