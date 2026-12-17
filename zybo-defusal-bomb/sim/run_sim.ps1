# ==============================================================================
# File        : run_sim.ps1
# Project     : ZynqBomb (100% Pure VHDL) - Automated GHDL Verification Runner
# Usage       : powershell -ExecutionPolicy Bypass -File .\sim\run_sim.ps1
# ==============================================================================
$ErrorActionPreference = 'Stop'

$root   = Split-Path -Parent $PSScriptRoot
$work   = Join-Path $root 'sim\work'
$waves  = Join-Path $root 'docs\verification_results'

New-Item -ItemType Directory -Path $work  -Force | Out-Null
New-Item -ItemType Directory -Path $waves -Force | Out-Null

$rtlFiles = @(
    'rtl\pkg\bomb_pkg.vhd',
    'rtl\ip_repo\input_cond_ip\input_conditioner.vhd',
    'rtl\core\tick_gen.vhd',
    'rtl\core\lfsr_rng.vhd',
    'rtl\core\countdown_timer.vhd',
    'rtl\core\rgb_pwm_ctrl.vhd',
    'rtl\modules\mod_wires.vhd',
    'rtl\modules\mod_button.vhd',
    'rtl\modules\mod_simon.vhd',
    'rtl\memory\morse_rom_bram.vhd',
    'rtl\modules\mod_morse.vhd',
    'rtl\memory\event_log_bram.vhd',
    'rtl\core\master_bomb_fsm.vhd',
    'rtl\core\bomb_top.vhd',
    'rtl\core\zybo_bomb_standalone.vhd'
)

$tbFiles = @(
    'sim\tb_input_conditioner.vhd',
    'sim\tb_countdown_timer.vhd',
    'sim\tb_mod_wires.vhd',
    'sim\tb_bram_modules.vhd',
    'sim\tb_bomb_top.vhd'
)

$tbEntities = @(
    'tb_input_conditioner',
    'tb_countdown_timer',
    'tb_mod_wires',
    'tb_bram_modules',
    'tb_bomb_top'
)

Write-Host "=== Compiling 100% Pure VHDL-93 RTL Sources ===" -ForegroundColor Cyan
foreach ($f in $rtlFiles) {
    $full = Join-Path $root $f
    Write-Host "  [ANALYZE] $f"
    ghdl -a --std=93 --workdir="$work" "$full"
    if ($LASTEXITCODE -ne 0) { throw "Compilation failed for $f" }
}

Write-Host "`n=== Compiling Self-Checking Testbenches ===" -ForegroundColor Cyan
foreach ($f in $tbFiles) {
    $full = Join-Path $root $f
    Write-Host "  [ANALYZE] $f"
    ghdl -a --std=93 --workdir="$work" "$full"
    if ($LASTEXITCODE -ne 0) { throw "Compilation failed for $f" }
}

Write-Host "`n=== Elaborating & Running Self-Checking Simulations ===" -ForegroundColor Cyan
foreach ($tb in $tbEntities) {
    $vcd = Join-Path $waves "$tb.vcd"
    Write-Host "`n--- Running $tb ---" -ForegroundColor Yellow
    ghdl -e --std=93 --workdir="$work" $tb
    if ($LASTEXITCODE -ne 0) { throw "Elaboration failed for $tb" }

    ghdl -r --std=93 --workdir="$work" $tb --assert-level=error --vcd="$vcd"
    if ($LASTEXITCODE -ne 0) { throw "Simulation assertions FAILED in $tb!" }
    Write-Host "  [OK] $tb PASSED (waveform -> docs/verification_results/$tb.vcd)" -ForegroundColor Green
}

Write-Host "`n=== ALL 15 VHDL FILES & 5 TESTBENCHES PASSED (0 ERRORS) ===" -ForegroundColor Green
