--------------------------------------------------------------------------------
-- File        : tb_countdown_timer.vhd
-- Project     : ZynqBomb (Module 4: Self-Checking Testbench)
-- Description : Verifies BCD borrow chain, strike-based acceleration (0/1/2
--               strikes), active-digit match flags, and 00:00 expiry.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_countdown_timer is
end entity tb_countdown_timer;

architecture sim of tb_countdown_timer is

    constant CLK_PERIOD : time := 20 ns;

    signal clk          : std_logic := '0';
    signal rst          : std_logic := '1';
    signal tick_100hz   : std_logic := '0';
    signal load         : std_logic := '0';
    signal run_en       : std_logic := '0';
    signal strikes      : std_logic_vector(1 downto 0) := "00";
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
    signal sim_done     : boolean := false;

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
        end loop;
        wait until rising_edge(c);
        wait for 1 ns;
    end procedure;

begin

    -- Start at 01:02 (62 seconds) to test minute-borrow (01:00 -> 00:59) + expiry
    uut : entity work.countdown_timer
        generic map (
            INIT_SEC_TOTAL => 62,
            SIM_FAST_MODE  => true -- 0 strikes=4 ticks, 1 strike=3, 2 strikes=2
        )
        port map (
            clk          => clk,
            rst          => rst,
            tick_100hz   => tick_100hz,
            load         => load,
            run_en       => run_en,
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

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    stim_proc : process
    begin
        rst <= '1';
        wait for CLK_PERIOD * 2;
        rst <= '0';
        wait for CLK_PERIOD;

        -- Initial state: 01:02
        assert min_ones = x"1" and sec_tens = x"0" and sec_ones = x"2"
            report "FAIL: Initial BCD time not 01:02!" severity error;
        assert has_digit_1 = '1' and has_digit_0 = '1' and has_digit_4 = '0'
            report "FAIL: Active digit flags wrong at 01:02!" severity error;

        -- Run 3 seconds at 0 strikes (3 * 4 = 12 ticks): 01:02 -> 01:01 -> 01:00 -> 00:59
        run_en  <= '1';
        strikes <= "00";
        step_ticks(tick_100hz, clk, 12);
        assert min_ones = x"0" and sec_tens = x"5" and sec_ones = x"9"
            report "FAIL: Minute BCD borrow failed (expected 00:59)!" severity error;
        assert has_digit_5 = '1' and has_digit_0 = '1'
            report "FAIL: Active digit flags wrong at 00:59!" severity error;

        -- Switch to 1 strike (3 ticks/sec): 5 seconds = 15 ticks -> 00:54
        strikes <= "01";
        step_ticks(tick_100hz, clk, 15);
        assert min_ones = x"0" and sec_tens = x"5" and sec_ones = x"4"
            report "FAIL: 1-strike speedup failed (expected 00:54)!" severity error;
        assert has_digit_4 = '1' and has_digit_5 = '1'
            report "FAIL: has_digit_4/5 wrong at 00:54!" severity error;

        -- Switch to 2 strikes (2 ticks/sec): remaining 54 seconds = 108 ticks -> 00:00
        strikes <= "10";
        step_ticks(tick_100hz, clk, 108);
        assert sec_total = x"00" and time_expired = '1'
            report "FAIL: Timer did not expire at 00:00!" severity error;

        report "PASS: tb_countdown_timer completed all assertions!" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
