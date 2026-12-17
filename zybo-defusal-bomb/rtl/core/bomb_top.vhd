--------------------------------------------------------------------------------
-- File        : bomb_top.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb (100% Pure VHDL)
-- Course      : Digital System Design (Module 5: Structural Top-Level +
--               Module 7: Add Module to Block Design)
-- Standard    : VHDL-93 (uses only std_logic / std_logic_vector on top ports
--               for clean Vivado IP Integrator "Add Module" compatibility)
-- Description : Structural top-level wiring LFSR, BCD Countdown Timer, RGB PWM,
--               Master Bomb FSM, 4 KTANE Puzzle Modules, and Black Box BRAM.
--               100% pure VHDL - no Zynq PS or C software required!
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.bomb_pkg.all;

entity bomb_top is
    generic (
        INIT_SEC_TOTAL : integer := 180;   -- 03:00 default countdown
        SIM_FAST_MODE  : boolean := false  -- Set true in testbenches
    );
    port (
        clk            : in  std_logic;
        rst            : in  std_logic;
        tick_100hz     : in  std_logic;
        -- Conditioned inputs from input_conditioner IP
        btn_level      : in  std_logic_vector(3 downto 0);
        btn_rise       : in  std_logic_vector(3 downto 0);
        btn_fall       : in  std_logic_vector(3 downto 0);
        sw_level       : in  std_logic_vector(3 downto 0);
        sw_change      : in  std_logic_vector(3 downto 0);
        -- Zybo Z7-10 physical LEDs
        led            : out std_logic_vector(3 downto 0);
        led6_r         : out std_logic;
        led6_g         : out std_logic;
        led6_b         : out std_logic;
        -- Diagnostic / Simulation observation ports (leave open in hardware)
        dbg_state      : out std_logic_vector(2 downto 0);
        dbg_strikes    : out std_logic_vector(1 downto 0);
        dbg_solved     : out std_logic_vector(3 downto 0);
        dbg_sec_ones   : out std_logic_vector(3 downto 0);
        dbg_seed       : out std_logic_vector(15 downto 0);
        dbg_log_count  : out std_logic_vector(5 downto 0);
        dbg_log_dout   : out std_logic_vector(15 downto 0)
    );
end entity bomb_top;

architecture structural of bomb_top is

    ----------------------------------------------------------------------------
    -- Component Declarations (Module 5: Structural Style)
    ----------------------------------------------------------------------------
    component lfsr_rng is
        port (
            clk      : in  std_logic;
            rst      : in  std_logic;
            latch_en : in  std_logic;
            seed_out : out std_logic_vector(15 downto 0);
            raw_lfsr : out std_logic_vector(15 downto 0)
        );
    end component;

    component countdown_timer is
        generic (
            INIT_SEC_TOTAL : integer := 180;
            SIM_FAST_MODE  : boolean := false
        );
        port (
            clk          : in  std_logic;
            rst          : in  std_logic;
            tick_100hz   : in  std_logic;
            load         : in  std_logic;
            run_en       : in  std_logic;
            strikes      : in  std_logic_vector(1 downto 0);
            min_tens     : out std_logic_vector(3 downto 0);
            min_ones     : out std_logic_vector(3 downto 0);
            sec_tens     : out std_logic_vector(3 downto 0);
            sec_ones     : out std_logic_vector(3 downto 0);
            sec_total    : out std_logic_vector(7 downto 0);
            has_digit_0  : out std_logic;
            has_digit_1  : out std_logic;
            has_digit_4  : out std_logic;
            has_digit_5  : out std_logic;
            time_expired : out std_logic
        );
    end component;

    component rgb_pwm_ctrl is
        port (
            clk        : in  std_logic;
            rst        : in  std_logic;
            tick_100hz : in  std_logic;
            mode       : in  rgb_mode_t;
            led6_r     : out std_logic;
            led6_g     : out std_logic;
            led6_b     : out std_logic
        );
    end component;

    component mod_wires is
        port (
            clk             : in  std_logic;
            rst             : in  std_logic;
            enable          : in  std_logic;
            start_round     : in  std_logic;
            wire_colors     : in  std_logic_vector(7 downto 0);
            serial_odd      : in  std_logic;
            sw_change       : in  std_logic_vector(3 downto 0);
            solved          : out std_logic;
            strike_pulse    : out std_logic;
            target_wire_dbg : out std_logic_vector(1 downto 0)
        );
    end component;

    component mod_button is
        port (
            clk          : in  std_logic;
            rst          : in  std_logic;
            enable       : in  std_logic;
            start_round  : in  std_logic;
            btn_color    : in  color_t;
            btn0_level   : in  std_logic;
            btn0_rise    : in  std_logic;
            btn0_fall    : in  std_logic;
            sec_ones     : in  std_logic_vector(3 downto 0);
            holding_out  : out std_logic;
            solved       : out std_logic;
            strike_pulse : out std_logic
        );
    end component;

    component mod_simon is
        generic (
            SIM_FAST_MODE : boolean := false
        );
        port (
            clk          : in  std_logic;
            rst          : in  std_logic;
            enable       : in  std_logic;
            start_round  : in  std_logic;
            tick_100hz   : in  std_logic;
            seq_flat     : in  std_logic_vector(7 downto 0);
            strikes      : in  std_logic_vector(1 downto 0);
            btn_rise     : in  std_logic_vector(3 downto 0);
            led_out      : out std_logic_vector(3 downto 0);
            sub_stage    : out std_logic_vector(1 downto 0);
            solved       : out std_logic;
            strike_pulse : out std_logic
        );
    end component;

    component mod_morse is
        generic (
            SIM_FAST_MODE : boolean := false
        );
        port (
            clk          : in  std_logic;
            rst          : in  std_logic;
            enable       : in  std_logic;
            start_round  : in  std_logic;
            tick_100hz   : in  std_logic;
            word_id      : in  std_logic_vector(2 downto 0);
            sw_level     : in  std_logic_vector(3 downto 0);
            btn0_rise    : in  std_logic;
            morse_led    : out std_logic;
            solved       : out std_logic;
            strike_pulse : out std_logic
        );
    end component;

    component event_log_bram is
        generic (
            DATA_WIDTH : integer := 16;
            ADDR_WIDTH : integer := 6
        );
        port (
            clk   : in  std_logic;
            we    : in  std_logic;
            re    : in  std_logic;
            waddr : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);
            raddr : in  std_logic_vector(ADDR_WIDTH - 1 downto 0);
            din   : in  std_logic_vector(DATA_WIDTH - 1 downto 0);
            dout  : out std_logic_vector(DATA_WIDTH - 1 downto 0)
        );
    end component;

    component master_bomb_fsm is
        generic (
            SIM_FAST_MODE : boolean := false
        );
        port (
            clk            : in  std_logic;
            rst            : in  std_logic;
            tick_100hz     : in  std_logic;
            btn_level      : in  std_logic_vector(3 downto 0);
            btn_rise       : in  std_logic_vector(3 downto 0);
            serial_id      : in  std_logic_vector(3 downto 0);
            wire_colors    : in  std_logic_vector(7 downto 0);
            btn_color      : in  color_t;
            time_expired   : in  std_logic;
            sec_ones       : in  std_logic_vector(3 downto 0);
            sec_total      : in  std_logic_vector(7 downto 0);
            wires_solved   : in  std_logic;
            wires_strike   : in  std_logic;
            button_solved  : in  std_logic;
            button_strike  : in  std_logic;
            button_holding : in  std_logic;
            simon_solved   : in  std_logic;
            simon_strike   : in  std_logic;
            simon_led      : in  std_logic_vector(3 downto 0);
            morse_solved   : in  std_logic;
            morse_strike   : in  std_logic;
            morse_led      : in  std_logic;
            start_round    : out std_logic;
            timer_run_en   : out std_logic;
            en_wires       : out std_logic;
            en_button      : out std_logic;
            en_simon       : out std_logic;
            en_morse       : out std_logic;
            state_code     : out state_code_t;
            strikes_out    : out std_logic_vector(1 downto 0);
            solved_mask    : out std_logic_vector(3 downto 0);
            led_out        : out std_logic_vector(3 downto 0);
            rgb_mode       : out rgb_mode_t;
            log_we         : out std_logic;
            log_waddr      : out std_logic_vector(5 downto 0);
            log_din        : out std_logic_vector(15 downto 0);
            log_re         : out std_logic;
            log_raddr      : out std_logic_vector(5 downto 0);
            log_dout       : in  std_logic_vector(15 downto 0);
            log_count      : out std_logic_vector(5 downto 0)
        );
    end component;

    -- Explicit VHDL-93 component bindings (GHDL & Vivado compatible)
    for all : lfsr_rng        use entity work.lfsr_rng;
    for all : countdown_timer use entity work.countdown_timer;
    for all : rgb_pwm_ctrl    use entity work.rgb_pwm_ctrl;
    for all : mod_wires       use entity work.mod_wires;
    for all : mod_button      use entity work.mod_button;
    for all : mod_simon       use entity work.mod_simon;
    for all : mod_morse       use entity work.mod_morse;
    for all : event_log_bram  use entity work.event_log_bram;
    for all : master_bomb_fsm use entity work.master_bomb_fsm;

    ----------------------------------------------------------------------------
    -- Internal Structural Interconnect Signals
    ----------------------------------------------------------------------------
    signal seed        : std_logic_vector(15 downto 0);
    signal raw_lfsr_s  : std_logic_vector(15 downto 0);
    signal start_round : std_logic;

    signal serial_id     : std_logic_vector(3 downto 0);
    signal wire_colors   : std_logic_vector(7 downto 0);
    signal btn_color     : color_t;
    signal simon_seq     : std_logic_vector(7 downto 0);
    signal morse_word_id : std_logic_vector(2 downto 0);

    signal timer_run_en : std_logic;
    signal min_tens     : std_logic_vector(3 downto 0);
    signal min_ones     : std_logic_vector(3 downto 0);
    signal sec_tens     : std_logic_vector(3 downto 0);
    signal sec_ones     : std_logic_vector(3 downto 0);
    signal sec_total    : std_logic_vector(7 downto 0);
    signal has_digit_0  : std_logic;
    signal has_digit_1  : std_logic;
    signal has_digit_4  : std_logic;
    signal has_digit_5  : std_logic;
    signal time_expired : std_logic;

    signal en_wires,  wires_solved,  wires_strike  : std_logic;
    signal en_button, button_solved, button_strike : std_logic;
    signal button_holding                          : std_logic;
    signal en_simon,  simon_solved,  simon_strike  : std_logic;
    signal simon_led                               : std_logic_vector(3 downto 0);
    signal simon_substage                          : std_logic_vector(1 downto 0);
    signal en_morse,  morse_solved,  morse_strike  : std_logic;
    signal morse_led                               : std_logic;
    signal target_wire_dbg                         : std_logic_vector(1 downto 0);

    signal state_code  : state_code_t;
    signal strikes     : std_logic_vector(1 downto 0);
    signal solved_mask : std_logic_vector(3 downto 0);
    signal rgb_mode    : rgb_mode_t;

    signal log_we    : std_logic;
    signal log_waddr : std_logic_vector(5 downto 0);
    signal log_din   : std_logic_vector(15 downto 0);
    signal log_re    : std_logic;
    signal log_raddr : std_logic_vector(5 downto 0);
    signal log_dout  : std_logic_vector(15 downto 0);
    signal log_count : std_logic_vector(5 downto 0);

begin

    ----------------------------------------------------------------------------
    -- Seed Slicing (Module 2 Dataflow)
    ----------------------------------------------------------------------------
    serial_id     <= seed(3 downto 0);
    wire_colors   <= seed(11 downto 4);
    btn_color     <= seed(13 downto 12);
    morse_word_id <= seed(14 downto 12);
    simon_seq     <= seed(15 downto 14) &
                     (seed(9 downto 8) xor "10") &
                     (seed(5 downto 4) xor "01") &
                     seed(1 downto 0);

    ----------------------------------------------------------------------------
    -- Core Component Instantiations (Module 5: Named Association)
    ----------------------------------------------------------------------------
    u_lfsr : lfsr_rng
        port map (
            clk      => clk,
            rst      => rst,
            latch_en => start_round,
            seed_out => seed,
            raw_lfsr => raw_lfsr_s
        );

    u_timer : countdown_timer
        generic map (
            INIT_SEC_TOTAL => INIT_SEC_TOTAL,
            SIM_FAST_MODE  => SIM_FAST_MODE
        )
        port map (
            clk          => clk,
            rst          => rst,
            tick_100hz   => tick_100hz,
            load         => start_round,
            run_en       => timer_run_en,
            strikes      => strikes,
            min_tens     => min_tens,
            min_ones     => min_ones,
            sec_tens     => sec_tens,
            sec_ones     => sec_ones,
            sec_total    => sec_total,
            has_digit_0  => has_digit_0,
            has_digit_1  => has_digit_1,
            has_digit_4  => has_digit_4,
            has_digit_5  => has_digit_5,
            time_expired => time_expired
        );

    u_rgb : rgb_pwm_ctrl
        port map (
            clk        => clk,
            rst        => rst,
            tick_100hz => tick_100hz,
            mode       => rgb_mode,
            led6_r     => led6_r,
            led6_g     => led6_g,
            led6_b     => led6_b
        );

    ----------------------------------------------------------------------------
    -- 4 KTANE Puzzle Module Instantiations
    ----------------------------------------------------------------------------
    u_wires : mod_wires
        port map (
            clk             => clk,
            rst             => rst,
            enable          => en_wires,
            start_round     => start_round,
            wire_colors     => wire_colors,
            serial_odd      => serial_id(0),
            sw_change       => sw_change,
            solved          => wires_solved,
            strike_pulse    => wires_strike,
            target_wire_dbg => target_wire_dbg
        );

    u_button : mod_button
        port map (
            clk          => clk,
            rst          => rst,
            enable       => en_button,
            start_round  => start_round,
            btn_color    => btn_color,
            btn0_level   => btn_level(0),
            btn0_rise    => btn_rise(0),
            btn0_fall    => btn_fall(0),
            sec_ones     => sec_ones,
            holding_out  => button_holding,
            solved       => button_solved,
            strike_pulse => button_strike
        );

    u_simon : mod_simon
        generic map (
            SIM_FAST_MODE => SIM_FAST_MODE
        )
        port map (
            clk          => clk,
            rst          => rst,
            enable       => en_simon,
            start_round  => start_round,
            tick_100hz   => tick_100hz,
            seq_flat     => simon_seq,
            strikes      => strikes,
            btn_rise     => btn_rise,
            led_out      => simon_led,
            sub_stage    => simon_substage,
            solved       => simon_solved,
            strike_pulse => simon_strike
        );

    u_morse : mod_morse
        generic map (
            SIM_FAST_MODE => SIM_FAST_MODE
        )
        port map (
            clk          => clk,
            rst          => rst,
            enable       => en_morse,
            start_round  => start_round,
            tick_100hz   => tick_100hz,
            word_id      => morse_word_id,
            sw_level     => sw_level,
            btn0_rise    => btn_rise(0),
            morse_led    => morse_led,
            solved       => morse_solved,
            strike_pulse => morse_strike
        );

    ----------------------------------------------------------------------------
    -- Module 8: Black Box Event Logger (Simple Dual-Port BRAM)
    ----------------------------------------------------------------------------
    u_event_log : event_log_bram
        generic map (
            DATA_WIDTH => 16,
            ADDR_WIDTH => 6
        )
        port map (
            clk   => clk,
            we    => log_we,
            re    => log_re,
            waddr => log_waddr,
            raddr => log_raddr,
            din   => log_din,
            dout  => log_dout
        );

    ----------------------------------------------------------------------------
    -- Master Bomb FSM
    ----------------------------------------------------------------------------
    u_master : master_bomb_fsm
        generic map (
            SIM_FAST_MODE => SIM_FAST_MODE
        )
        port map (
            clk            => clk,
            rst            => rst,
            tick_100hz     => tick_100hz,
            btn_level      => btn_level,
            btn_rise       => btn_rise,
            serial_id      => serial_id,
            wire_colors    => wire_colors,
            btn_color      => btn_color,
            time_expired   => time_expired,
            sec_ones       => sec_ones,
            sec_total      => sec_total,
            wires_solved   => wires_solved,
            wires_strike   => wires_strike,
            button_solved  => button_solved,
            button_strike  => button_strike,
            button_holding => button_holding,
            simon_solved   => simon_solved,
            simon_strike   => simon_strike,
            simon_led      => simon_led,
            morse_solved   => morse_solved,
            morse_strike   => morse_strike,
            morse_led      => morse_led,
            start_round    => start_round,
            timer_run_en   => timer_run_en,
            en_wires       => en_wires,
            en_button      => en_button,
            en_simon       => en_simon,
            en_morse       => en_morse,
            state_code     => state_code,
            strikes_out    => strikes,
            solved_mask    => solved_mask,
            led_out        => led,
            rgb_mode       => rgb_mode,
            log_we         => log_we,
            log_waddr      => log_waddr,
            log_din        => log_din,
            log_re         => log_re,
            log_raddr      => log_raddr,
            log_dout       => log_dout,
            log_count      => log_count
        );

    -- Diagnostic / Simulation outputs
    dbg_state     <= state_code;
    dbg_strikes   <= strikes;
    dbg_solved    <= solved_mask;
    dbg_sec_ones  <= sec_ones;
    dbg_seed      <= seed;
    dbg_log_count <= log_count;
    dbg_log_dout  <= log_dout;

end architecture structural;
