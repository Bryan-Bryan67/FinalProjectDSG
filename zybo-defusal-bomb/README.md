# ZynqBomb — 100% Pure-VHDL Zybo Z7-10 Defusal Bomb

A *Keep Talking and Nobody Explodes*-inspired **standalone hardware bomb defusal system** written in **100% pure VHDL-93** for the **Digilent Zybo Z7-10** (zero external peripherals, zero C code, zero Vitis required!).

## Course Module Integration (Modules 2–8, 100% VHDL)

| Module | Topic | Pure-VHDL Implementation in ZynqBomb |
| :--- | :--- | :--- |
| **Module 2** | Dataflow VHDL | Combinational 4-wire decision engine (`mod_wires.vhd`), LFSR XOR feedback, binary BCD digit matcher, LED/RGB multiplexing |
| **Module 3** | Behavioral VHDL | Master Bomb FSM + Wire Scanner (`master_bomb_fsm.vhd`), variable-speed BCD countdown timer (`countdown_timer.vhd`), Button & Simon FSMs, RGB PWM (`rgb_pwm_ctrl.vhd`) |
| **Module 4** | Self-Checking Testbenches | Automated `assert`/`report` unit & full-system testbenches (`sim/`) verified with GHDL & Vivado Simulator |
| **Module 5** | Structural & Modularity | Shared `bomb_pkg.vhd` (types, constants, pure functions), generics (`SIM_FAST_MODE`), structural `bomb_top.vhd` & `zybo_bomb_standalone.vhd` |
| **Module 6** | Synthesis & Zybo XDC | Zybo Z7-10 pinout (`constraints/zybo_bomb.xdc`), 2-FF synchronizer, debouncer, rising/falling edges & 2s hold-reset (`input_conditioner.vhd`) |
| **Module 7** | IP Cores & Block Design | Pure-PL Block Design (`vivado/build_bd.tcl`): `clk_wiz` (125 → 50 MHz + `locked` reset), `c_counter_binary` (100 Hz tick), packaged `input_conditioner` IP, `bomb_top` RTL module |
| **Module 8** | Memory Systems & BRAM | Synchronous inferred BRAM ROM (`morse_rom_bram.vhd`) & Simple Dual-Port BRAM Black Box Event Logger (`event_log_bram.vhd`) with hardware `BTN1` LED replay (`ram_style = "block"`) |

*(Optional Module 9 bonus: If you want the Zybo to boot straight into the bomb on power-up without JTAG, package the `.bit` file into a QSPI `BOOT.bin` using the standard Module 9 flow — no custom C code needed!)*

## Directory Structure

```text
zybo-defusal-bomb/
├── constraints/zybo_bomb.xdc     # Verified Zybo Z7-10 physical pin constraints
├── docs/bomb_defusal_manual.md   # Printable physical Expert Defusal Manual
├── rtl/
│   ├── pkg/bomb_pkg.vhd          # Shared types, constants & helper functions
│   ├── ip_repo/input_cond_ip/    # Synchronizer, debouncer, edge & hold-reset IP
│   ├── core/                     # tick_gen, lfsr_rng, countdown_timer, rgb_pwm_ctrl,
│   │                             # master_bomb_fsm, bomb_top, zybo_bomb_standalone
│   ├── modules/                  # 4 KTANE puzzle modules (Wires, Button, Simon, Morse)
│   └── memory/                   # BRAM Morse ROM & Dual-Port Event Log RAM
├── sim/                          # 5 self-checking VHDL testbenches + run_sim.ps1
└── vivado/build_bd.tcl           # Pure-PL Vivado Block Design build script
```

## Quick Simulation (GHDL)

Compile all 15 VHDL-93 files and run all 5 self-checking testbenches:

```powershell
powershell -ExecutionPolicy Bypass -File .\sim\run_sim.ps1
```

## Programming the Physical Zybo Z7-10 in Vivado (Two 100% VHDL Flows)

* **Option A — Module 7 Block Design Flow (Recommended):**
  1. Open Vivado → Tcl Console → `cd <repo-path>` → `source vivado/build_bd.tcl`.
  2. Click **Generate Bitstream** → **Open Hardware Manager → Auto Connect → Program Device**.
* **Option B — Direct Pure-RTL Flow (No Block Design):**
  1. Add all files in `rtl/` + `constraints/zybo_bomb.xdc` (uncomment the `create_clock` line in `zybo_bomb.xdc`).
  2. Set `zybo_bomb_standalone` as Top Module → **Generate Bitstream** → **Program Device**.
