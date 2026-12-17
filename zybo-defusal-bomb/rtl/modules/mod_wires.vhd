--------------------------------------------------------------------------------
-- File        : mod_wires.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Module 2 Dataflow + Module 3 Behavioral)
-- Standard    : VHDL-93
-- Description : Stage 1 (Wires) puzzle module. Pure combinational dataflow
--               evaluates the 5 manual rules from 4 wire colors + serial parity.
--               Flipping the target switch solves the stage; flipping any other
--               switch pulses strike_pulse for 1 clock cycle.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bomb_pkg.all;

entity mod_wires is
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
end entity mod_wires;

architecture rtl of mod_wires is

    signal red_cnt     : integer range 0 to 4;
    signal blue_cnt    : integer range 0 to 4;
    signal yellow_cnt  : integer range 0 to 4;
    signal last_red    : std_logic_vector(1 downto 0);
    signal target_wire : std_logic_vector(1 downto 0);

    signal solved_reg : std_logic := '0';
    signal strike_reg : std_logic := '0';

begin

    ----------------------------------------------------------------------------
    -- Module 2 Dataflow: Combinational 5-Rule Wire Evaluator
    ----------------------------------------------------------------------------
    red_cnt    <= count_wire_color(wire_colors, COL_RED);
    blue_cnt   <= count_wire_color(wire_colors, COL_BLUE);
    yellow_cnt <= count_wire_color(wire_colors, COL_YELLOW);
    last_red   <= find_last_wire_of_color(wire_colors, COL_RED);

    target_wire <= last_red when (red_cnt > 1 and serial_odd = '1') else
                   "00"     when (wire_colors(7 downto 6) = COL_YELLOW and red_cnt = 0) else
                   "00"     when (blue_cnt = 1) else
                   "11"     when (yellow_cnt > 1) else
                   "01";

    ----------------------------------------------------------------------------
    -- Module 3 Behavioral: Switch-Cut Evaluation
    ----------------------------------------------------------------------------
    eval_proc : process(clk)
        variable target_idx : integer range 0 to 3;
    begin
        if rising_edge(clk) then
            strike_reg <= '0';

            if rst = '1' or start_round = '1' then
                solved_reg <= '0';
            elsif enable = '1' and solved_reg = '0' then
                if sw_change /= "0000" then
                    target_idx := to_integer(unsigned(target_wire));
                    if sw_change(target_idx) = '1' then
                        solved_reg <= '1';
                    else
                        strike_reg <= '1';
                    end if;
                end if;
            end if;
        end if;
    end process eval_proc;

    solved          <= solved_reg;
    strike_pulse    <= strike_reg;
    target_wire_dbg <= target_wire;

end architecture rtl;
