--------------------------------------------------------------------------------
-- File        : tb_mod_wires.vhd
-- Project     : ZynqBomb (Module 4: Self-Checking Testbench)
-- Description : Verifies all 5 Wire decision rules, wrong-wire strike pulse,
--               and correct-wire solve behavior.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.bomb_pkg.all;

entity tb_mod_wires is
end entity tb_mod_wires;

architecture sim of tb_mod_wires is

    constant CLK_PERIOD : time := 20 ns;

    signal clk             : std_logic := '0';
    signal rst             : std_logic := '1';
    signal enable          : std_logic := '0';
    signal start_round     : std_logic := '0';
    signal wire_colors     : std_logic_vector(7 downto 0) := (others => '0');
    signal serial_odd      : std_logic := '0';
    signal sw_change       : std_logic_vector(3 downto 0) := (others => '0');
    signal solved          : std_logic;
    signal strike_pulse    : std_logic;
    signal target_wire_dbg : std_logic_vector(1 downto 0);
    signal sim_done        : boolean := false;

begin

    uut : entity work.mod_wires
        port map (
            clk             => clk,
            rst             => rst,
            enable          => enable,
            start_round     => start_round,
            wire_colors     => wire_colors,
            serial_odd      => serial_odd,
            sw_change       => sw_change,
            solved          => solved,
            strike_pulse    => strike_pulse,
            target_wire_dbg => target_wire_dbg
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
        rst <= '1'; wait for CLK_PERIOD * 2; rst <= '0';

        -- Rule 1: >=2 RED and serial odd -> cut LAST RED (here SW2 is RED, SW3 is BLUE)
        -- [SW3=BLUE, SW2=RED, SW1=WHITE, SW0=RED]
        wire_colors <= COL_BLUE & COL_RED & COL_WHITE & COL_RED;
        serial_odd  <= '1';
        wait for CLK_PERIOD;
        assert target_wire_dbg = "10"
            report "FAIL: Rule 1 failed (expected SW2 / '10')!" severity error;

        -- Rule 2: SW3=YELLOW and 0 RED -> cut SW0
        wire_colors <= COL_YELLOW & COL_BLUE & COL_BLUE & COL_WHITE;
        serial_odd  <= '1';
        wait for CLK_PERIOD;
        assert target_wire_dbg = "00"
            report "FAIL: Rule 2 failed (expected SW0 / '00')!" severity error;

        -- Rule 3: Exactly 1 BLUE -> cut SW0
        wire_colors <= COL_WHITE & COL_RED & COL_BLUE & COL_WHITE;
        serial_odd  <= '0';
        wait for CLK_PERIOD;
        assert target_wire_dbg = "00"
            report "FAIL: Rule 3 failed (expected SW0 / '00')!" severity error;

        -- Rule 4: >1 YELLOW (no Rule 1/2/3) -> cut SW3
        wire_colors <= COL_WHITE & COL_YELLOW & COL_YELLOW & COL_RED;
        serial_odd  <= '0';
        wait for CLK_PERIOD;
        assert target_wire_dbg = "11"
            report "FAIL: Rule 4 failed (expected SW3 / '11')!" severity error;

        -- Rule 5: Fallback -> cut SW1
        wire_colors <= COL_WHITE & COL_RED & COL_WHITE & COL_RED;
        serial_odd  <= '0'; -- Even serial bypasses Rule 1!
        wait for CLK_PERIOD;
        assert target_wire_dbg = "01"
            report "FAIL: Rule 5 failed (expected SW1 / '01')!" severity error;

        -- Runtime test on Rule 5: wrong flip SW0 -> strike, right flip SW1 -> solved
        enable <= '1';
        wait until rising_edge(clk);
        sw_change <= "0001"; -- Wrong wire SW0
        wait until rising_edge(clk);
        sw_change <= "0000";
        wait for 1 ns;
        assert strike_pulse = '1' and solved = '0'
            report "FAIL: Wrong wire did not pulse strike!" severity error;

        wait until rising_edge(clk);
        sw_change <= "0010"; -- Correct wire SW1
        wait until rising_edge(clk);
        sw_change <= "0000";
        wait for 1 ns;
        assert solved = '1' and strike_pulse = '0'
            report "FAIL: Correct wire did not solve Stage 1!" severity error;

        report "PASS: tb_mod_wires completed all assertions!" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
