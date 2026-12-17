--------------------------------------------------------------------------------
-- File        : tb_bomb_top.vhd
-- Project     : ZynqBomb (Module 4: Full-System Self-Checking Testbench)
-- Description : 100% Pure-VHDL end-to-end simulation of input_conditioner +
--               bomb_top covering all standalone Zybo Z7-10 gameplay flows:
--               - Scenario A: Complete 4-stage defusal (Wires + Scanner +
--                 BTN2 Time Peek -> Button live sec_ones -> Simon Says ->
--                 Morse BRAM ROM -> DEFUSED) + BTN1 Black Box BRAM Replay!
--               - Scenario B: 3 Strikes -> immediate DETONATED!
--               - Scenario C: BTN3 Hold-Reset + Countdown Timeout -> DETONATED!
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bomb_pkg.all;

entity tb_bomb_top is
end entity tb_bomb_top;

architecture sim of tb_bomb_top is

    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal rst          : std_logic := '1';
    signal tick_100hz   : std_logic := '0';
    signal btn_raw      : std_logic_vector(3 downto 0) := (others => '0');
    signal sw_raw       : std_logic_vector(3 downto 0) := (others => '0');
    signal btn_level    : std_logic_vector(3 downto 0);
    signal btn_rise     : std_logic_vector(3 downto 0);
    signal btn_fall     : std_logic_vector(3 downto 0);
    signal sw_level     : std_logic_vector(3 downto 0);
    signal sw_change    : std_logic_vector(3 downto 0);
    signal hold_rst     : std_logic;
    signal sys_rst      : std_logic;

    signal led          : std_logic_vector(3 downto 0);
    signal led6_r       : std_logic;
    signal led6_g       : std_logic;
    signal led6_b       : std_logic;

    signal t_state      : std_logic_vector(2 downto 0);
    signal t_strikes    : std_logic_vector(1 downto 0);
    signal t_solved     : std_logic_vector(3 downto 0);
    signal t_sec_ones   : std_logic_vector(3 downto 0);
    signal t_seed       : std_logic_vector(15 downto 0);
    signal t_log_count  : std_logic_vector(5 downto 0);
    signal t_log_dout   : std_logic_vector(15 downto 0);

    signal sim_done     : boolean := false;

    -- Seed slice aliases (matching bomb_top)
    signal t_serial     : std_logic_vector(3 downto 0);
    signal t_wires      : std_logic_vector(7 downto 0);
    signal t_btn_color  : color_t;
    signal t_morse_id   : std_logic_vector(2 downto 0);

    function morse_answer(id : std_logic_vector(2 downto 0)) return std_logic_vector is
    begin
        case id is
            when "000"  => return "0011"; -- SOS
            when "001"  => return "0101"; -- RED
            when "010"  => return "0110"; -- CUT
            when "011"  => return "1001"; -- ARM
            when "100"  => return "1010"; -- BIT
            when "101"  => return "1100"; -- HEX
            when "110"  => return "1101"; -- RUN
            when others => return "1111"; -- END
        end case;
    end function;

    function expected_wire_idx(
        wires      : std_logic_vector(7 downto 0);
        serial_odd : std_logic
    ) return integer is
        variable r_cnt, b_cnt, y_cnt : integer;
    begin
        r_cnt := count_wire_color(wires, COL_RED);
        b_cnt := count_wire_color(wires, COL_BLUE);
        y_cnt := count_wire_color(wires, COL_YELLOW);
        if r_cnt > 1 and serial_odd = '1' then
            return to_integer(unsigned(find_last_wire_of_color(wires, COL_RED)));
        elsif wires(7 downto 6) = COL_YELLOW and r_cnt = 0 then
            return 0;
        elsif b_cnt = 1 then
            return 0;
        elsif y_cnt > 1 then
            return 3;
        else
            return 1;
        end if;
    end function;

    procedure step_ticks(
        signal tick : out std_logic;
        signal c    : in  std_logic;
        constant n  : in  integer
    ) is
    begin
        for i in 1 to n loop
            wait until rising_edge(c);
            tick <= '1';
            wait until rising_edge(c);
            tick <= '0';
            wait until rising_edge(c);
        end loop;
    end procedure;

    procedure press_btn(
        signal b     : out std_logic_vector(3 downto 0);
        signal tick  : out std_logic;
        signal c     : in  std_logic;
        constant idx : in  integer
    ) is
        variable v : std_logic_vector(3 downto 0) := (others => '0');
    begin
        v(idx) := '1';
        b <= v;
        wait for CLK_PERIOD * 3;
        step_ticks(tick, c, 2);
        b <= (others => '0');
        wait for CLK_PERIOD * 3;
        step_ticks(tick, c, 2);
    end procedure;

begin

    sys_rst <= rst or hold_rst;

    u_cond : entity work.input_conditioner
        generic map (
            DEBOUNCE_TICKS => 1,
            HOLD_RST_TICKS => 10
        )
        port map (
            clk        => clk,
            rst        => rst,
            tick_100hz => tick_100hz,
            btn_raw    => btn_raw,
            sw_raw     => sw_raw,
            btn_level  => btn_level,
            btn_rise   => btn_rise,
            btn_fall   => btn_fall,
            sw_level   => sw_level,
            sw_change  => sw_change,
            hold_rst   => hold_rst
        );

    u_bomb : entity work.bomb_top
        generic map (
            INIT_SEC_TOTAL => 90,
            SIM_FAST_MODE  => true
        )
        port map (
            clk           => clk,
            rst           => sys_rst,
            tick_100hz    => tick_100hz,
            btn_level     => btn_level,
            btn_rise      => btn_rise,
            btn_fall      => btn_fall,
            sw_level      => sw_level,
            sw_change     => sw_change,
            led           => led,
            led6_r        => led6_r,
            led6_g        => led6_g,
            led6_b        => led6_b,
            dbg_state     => t_state,
            dbg_strikes   => t_strikes,
            dbg_solved    => t_solved,
            dbg_sec_ones  => t_sec_ones,
            dbg_seed      => t_seed,
            dbg_log_count => t_log_count,
            dbg_log_dout  => t_log_dout
        );

    t_serial    <= t_seed(3 downto 0);
    t_wires     <= t_seed(11 downto 4);
    t_btn_color <= t_seed(13 downto 12);
    t_morse_id  <= t_seed(14 downto 12);

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    stim_proc : process
        variable target_w    : integer;
        variable wrong_w     : integer;
        variable target_dig  : std_logic_vector(3 downto 0);
        variable simon_seen  : std_logic_vector(7 downto 0) := (others => '0');
        variable led_idx     : std_logic_vector(1 downto 0);
        variable mapped_btn  : integer;
        variable captured    : integer;
        variable prev_led    : std_logic_vector(3 downto 0);
        variable guard_cnt   : integer;
        variable sw_next     : std_logic_vector(3 downto 0);
    begin
        -- Reset
        rst <= '1';
        wait for CLK_PERIOD * 5;
        rst <= '0';
        wait for CLK_PERIOD * 7;

        assert t_state = ST_IDLE report "FAIL: Must boot in ST_IDLE!" severity error;

        ------------------------------------------------------------------------
        -- SCENARIO A: Full 4-Stage Standalone Defusal + BTN1 BRAM Replay
        ------------------------------------------------------------------------
        report "=== SCENARIO A: Full 4-Stage Standalone Defusal ===" severity note;
        press_btn(btn_raw, tick_100hz, clk, 0);
        assert t_state = ST_WIRES report "FAIL: BTN0 did not start Stage 1 WIRES!" severity error;

        -- Verify BTN2 Status Peek shows Time Fuel Bar ("0011" for ~89s remaining)
        btn_raw <= "0100";
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);
        assert led = "0011"
            report "FAIL: BTN2 Status Peek did not show 2-LED time bar for ~89s!" severity error;
        btn_raw <= "0000";
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);

        -- Stage 1: Trigger 1 intentional strike, then cut correct wire
        target_w := expected_wire_idx(t_wires, t_serial(0));
        wrong_w  := (target_w + 1) mod 4;

        sw_next := sw_raw;
        sw_next(wrong_w) := not sw_next(wrong_w);
        sw_raw <= sw_next;
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);
        assert t_strikes = "01" and t_state = ST_WIRES
            report "FAIL: Wrong wire did not increment strikes to 1!" severity error;

        sw_next(target_w) := not sw_next(target_w);
        sw_raw <= sw_next;
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);
        assert t_state = ST_BUTTON and t_solved(0) = '1'
            report "FAIL: Correct wire did not advance to Stage 2 BUTTON!" severity error;

        -- Stage 2: Verify LD0-LD3 show live sec_ones, hold BTN0, release on target digit
        assert led = t_sec_ones
            report "FAIL: Stage 2 LEDs not showing live BCD sec_ones!" severity error;

        case t_btn_color is
            when COL_RED    => target_dig := "0001"; -- 1
            when COL_BLUE   => target_dig := "0100"; -- 4
            when COL_YELLOW => target_dig := "0101"; -- 5
            when others     => target_dig := "0000"; -- 0
        end case;

        btn_raw <= "0001"; -- Press & hold BTN0
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);

        guard_cnt := 0;
        while led /= target_dig loop
            step_ticks(tick_100hz, clk, 1);
            guard_cnt := guard_cnt + 1;
            assert guard_cnt < 100
                report "FAIL: Guard timeout waiting for Stage 2 sec_ones match!" severity failure;
        end loop;

        btn_raw <= "0000"; -- Release BTN0 on matching live LED BCD digit!
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);
        assert t_state = ST_SIMON and t_solved(1) = '1'
            report "FAIL: Valid button release did not advance to Stage 3 SIMON!" severity error;

        -- Stage 3: Watch Simon LED flashes and press strike-remapped buttons
        for stage in 0 to 3 loop
            captured  := 0;
            prev_led  := "0000";
            guard_cnt := 0;
            while captured <= stage loop
                step_ticks(tick_100hz, clk, 1);
                if led /= "0000" and prev_led = "0000" then
                    if    led = "0001" then led_idx := "00";
                    elsif led = "0010" then led_idx := "01";
                    elsif led = "0100" then led_idx := "10";
                    else                    led_idx := "11";
                    end if;
                    simon_seen(captured * 2 + 1 downto captured * 2) := led_idx;
                    captured := captured + 1;
                end if;
                prev_led  := led;
                guard_cnt := guard_cnt + 1;
                assert guard_cnt < 100
                    report "FAIL: Timeout watching Simon LED sequence!" severity failure;
            end loop;

            step_ticks(tick_100hz, clk, 4);

            for k in 0 to stage loop
                led_idx    := simon_seen(k * 2 + 1 downto k * 2);
                mapped_btn := to_integer(unsigned(simon_remap(led_idx, t_strikes)));
                press_btn(btn_raw, tick_100hz, clk, mapped_btn);
            end loop;
        end loop;

        assert t_state = ST_MORSE and t_solved(2) = '1'
            report "FAIL: Completing 4 Simon sub-stages did not advance to Stage 4 MORSE!" severity error;

        -- Stage 4: Set Morse switch code & submit on BTN0
        sw_raw <= morse_answer(t_morse_id);
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 3);
        press_btn(btn_raw, tick_100hz, clk, 0);

        assert t_state = ST_DEFUSED and t_solved = "1111" and led = "1111"
            report "FAIL: Correct Morse code did not DEFUSE the bomb!" severity error;

        -- Test Pure-VHDL Hardware Black Box BRAM Replay using BTN1!
        assert unsigned(t_log_count) = 6
            report "FAIL: Expected 6 Black Box BRAM log entries!" severity error;

        -- Tap BTN1 once -> reads BRAM addr 0 (EVT_GAME_START)
        press_btn(btn_raw, tick_100hz, clk, 1);
        assert t_log_dout(15 downto 13) = EVT_GAME_START
            report "FAIL: Hardware BRAM replay entry 0 not EVT_GAME_START!" severity error;

        -- Tap BTN1 again -> reads BRAM addr 1 (EVT_STRIKE)
        press_btn(btn_raw, tick_100hz, clk, 1);
        assert t_log_dout(15 downto 13) = EVT_STRIKE
            report "FAIL: Hardware BRAM replay entry 1 not EVT_STRIKE!" severity error;

        -- Tap BTN1 4 more times -> reads BRAM addr 5 (EVT_DEFUSED)
        for step_i in 1 to 4 loop
            press_btn(btn_raw, tick_100hz, clk, 1);
        end loop;
        assert t_log_dout(15 downto 13) = EVT_DEFUSED
            report "FAIL: Hardware BRAM replay entry 5 not EVT_DEFUSED!" severity error;

        report "PASS: Scenario A (Full Standalone Defusal + BTN1 BRAM Replay) verified!" severity note;

        ------------------------------------------------------------------------
        -- SCENARIO B: 3 Strikes -> DETONATED
        ------------------------------------------------------------------------
        report "=== SCENARIO B: 3-Strike Detonation ===" severity note;
        press_btn(btn_raw, tick_100hz, clk, 2); -- Return to IDLE via BTN2
        assert t_state = ST_IDLE report "FAIL: BTN2 did not return to ST_IDLE!" severity error;

        press_btn(btn_raw, tick_100hz, clk, 0); -- Start Round 2
        assert t_state = ST_WIRES report "FAIL: Round 2 did not enter ST_WIRES!" severity error;

        target_w := expected_wire_idx(t_wires, t_serial(0));
        wrong_w  := (target_w + 1) mod 4;

        for s in 1 to 3 loop
            sw_next := sw_raw;
            sw_next(wrong_w) := not sw_next(wrong_w);
            sw_raw <= sw_next;
            wait for CLK_PERIOD * 3;
            step_ticks(tick_100hz, clk, 2);
        end loop;

        assert t_state = ST_DETONATED and t_strikes = "11"
            report "FAIL: 3 strikes did not DETONATE the bomb!" severity error;
        report "PASS: Scenario B (3-Strike Detonation) verified!" severity note;

        ------------------------------------------------------------------------
        -- SCENARIO C: BTN3 Hold-Reset + Countdown Timeout -> DETONATED
        ------------------------------------------------------------------------
        report "=== SCENARIO C: BTN3 Hold-Reset + Timeout Detonation ===" severity note;
        btn_raw <= "1000";
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 13);
        btn_raw <= "0000";
        wait for CLK_PERIOD * 3;
        step_ticks(tick_100hz, clk, 2);
        assert t_state = ST_IDLE
            report "FAIL: BTN3 hold reset did not return to ST_IDLE!" severity error;

        press_btn(btn_raw, tick_100hz, clk, 0);
        step_ticks(tick_100hz, clk, 365);
        assert t_state = ST_DETONATED
            report "FAIL: Countdown expiry did not DETONATE the bomb!" severity error;

        report "PASS: Scenario C (BTN3 Hold-Reset + Timeout Detonation) verified!" severity note;
        report "=== ALL 100% PURE-VHDL FULL-SYSTEM ASSERTIONS PASSED! ===" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
