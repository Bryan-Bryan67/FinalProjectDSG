--------------------------------------------------------------------------------
-- File        : tb_input_conditioner.vhd
-- Project     : ZynqBomb (Module 4: Self-Checking Testbench)
-- Description : Verifies 2-FF sync, debouncing of noisy glitches, 1-cycle
--               rising/falling edges, switch toggle detect, and BTN3 hold reset.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity tb_input_conditioner is
end entity tb_input_conditioner;

architecture sim of tb_input_conditioner is

    constant CLK_PERIOD : time := 20 ns; -- 50 MHz

    signal clk        : std_logic := '0';
    signal rst        : std_logic := '1';
    signal tick_100hz : std_logic := '0';
    signal btn_raw    : std_logic_vector(3 downto 0) := (others => '0');
    signal sw_raw     : std_logic_vector(3 downto 0) := (others => '0');
    signal btn_level  : std_logic_vector(3 downto 0);
    signal btn_rise   : std_logic_vector(3 downto 0);
    signal btn_fall   : std_logic_vector(3 downto 0);
    signal sw_level   : std_logic_vector(3 downto 0);
    signal sw_change  : std_logic_vector(3 downto 0);
    signal hold_rst   : std_logic;
    signal sim_done   : boolean := false;

    procedure pulse_tick(signal tick : out std_logic; signal c : in std_logic) is
    begin
        wait until rising_edge(c);
        tick <= '1';
        wait until rising_edge(c);
        tick <= '0';
        wait until rising_edge(c);
    end procedure;

begin

    uut : entity work.input_conditioner
        generic map (
            DEBOUNCE_TICKS => 2,
            HOLD_RST_TICKS => 4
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

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    stim_proc : process
        variable rise_seen   : boolean := false;
        variable fall_seen   : boolean := false;
        variable sw_chg_seen : boolean := false;
    begin
        -- Reset
        rst <= '1';
        wait for CLK_PERIOD * 3;
        rst <= '0';
        wait for CLK_PERIOD * 2;

        -- Test 1: Short bounce glitch (only 1 tick) must be rejected
        btn_raw(0) <= '1';
        wait for CLK_PERIOD * 3; -- Let 2-FF sync propagate
        pulse_tick(tick_100hz, clk);
        btn_raw(0) <= '0';
        wait for CLK_PERIOD * 3;
        pulse_tick(tick_100hz, clk);
        assert btn_level(0) = '0'
            report "FAIL: Bounce glitch falsely accepted on BTN0!"
            severity error;

        -- Test 2: Valid BTN0 press (2 ticks) -> btn_level='1' & 1-cycle btn_rise
        btn_raw(0) <= '1';
        wait for CLK_PERIOD * 3;
        pulse_tick(tick_100hz, clk);
        wait until rising_edge(clk);
        tick_100hz <= '1';
        wait until rising_edge(clk);
        tick_100hz <= '0';
        wait for 1 ns;
        if btn_rise(0) = '1' then
            rise_seen := true;
        end if;
        wait until rising_edge(clk);
        wait for 1 ns;
        assert rise_seen and btn_level(0) = '1' and btn_rise(0) = '0'
            report "FAIL: BTN0 valid press did not produce clean 1-cycle rise!"
            severity error;

        -- Test 3: Release BTN0 -> btn_fall pulse
        btn_raw(0) <= '0';
        wait for CLK_PERIOD * 3;
        pulse_tick(tick_100hz, clk);
        wait until rising_edge(clk);
        tick_100hz <= '1';
        wait until rising_edge(clk);
        tick_100hz <= '0';
        wait for 1 ns;
        if btn_fall(0) = '1' then
            fall_seen := true;
        end if;
        wait until rising_edge(clk);
        wait for 1 ns;
        assert fall_seen and btn_level(0) = '0' and btn_fall(0) = '0'
            report "FAIL: BTN0 release did not produce clean 1-cycle fall!"
            severity error;

        -- Test 4: Switch toggle detection on SW2
        sw_raw(2) <= '1';
        wait for CLK_PERIOD * 3;
        pulse_tick(tick_100hz, clk);
        wait until rising_edge(clk);
        tick_100hz <= '1';
        wait until rising_edge(clk);
        tick_100hz <= '0';
        wait for 1 ns;
        if sw_change(2) = '1' then
            sw_chg_seen := true;
        end if;
        assert sw_chg_seen and sw_level(2) = '1'
            report "FAIL: SW2 toggle change not detected!"
            severity error;

        -- Test 5: BTN3 long hold triggers hold_rst after HOLD_RST_TICKS
        btn_raw(3) <= '1';
        wait for CLK_PERIOD * 3;
        for t in 1 to 7 loop
            pulse_tick(tick_100hz, clk);
        end loop;
        assert hold_rst = '1'
            report "FAIL: BTN3 long-press hold_rst did not assert!"
            severity error;

        btn_raw(3) <= '0';
        wait for CLK_PERIOD * 3;
        for t in 1 to 3 loop
            pulse_tick(tick_100hz, clk);
        end loop;
        assert hold_rst = '0'
            report "FAIL: hold_rst did not clear after releasing BTN3!"
            severity error;

        report "PASS: tb_input_conditioner completed all 5 assertions!" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
