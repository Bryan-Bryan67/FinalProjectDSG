--------------------------------------------------------------------------------
-- File        : mod_button.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb (100% Pure VHDL)
-- Course      : Digital System Design (Module 3: Behavioral FSM)
-- Standard    : VHDL-93
-- Description : Stage 2 (The Button) puzzle module - standalone board mode.
--               LD0-LD3 display the live 4-bit BCD sec_ones digit (9..0).
--               Player presses and holds BTN0 -> LD6 lights up in btn_color.
--               On release, sec_ones must match the manual's binary digit:
--                 RED    -> 1 ("0001")
--                 BLUE   -> 4 ("0100")
--                 YELLOW -> 5 ("0101")
--                 WHITE  -> 0 ("0000")
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.bomb_pkg.all;

entity mod_button is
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
end entity mod_button;

architecture behavioral of mod_button is

    type btn_state_t is (B_WAIT, B_HOLDING, B_SOLVED);

    signal state      : btn_state_t := B_WAIT;
    signal target_bcd : std_logic_vector(3 downto 0);
    signal digit_ok   : std_logic;
    signal strike_reg : std_logic := '0';

begin

    -- Module 2 Dataflow: Select required sec_ones BCD digit from RGB color
    target_bcd <= "0001" when btn_color = COL_RED    else -- 1
                  "0100" when btn_color = COL_BLUE   else -- 4
                  "0101" when btn_color = COL_YELLOW else -- 5
                  "0000";                                 -- 0 (WHITE)

    digit_ok <= '1' when sec_ones = target_bcd else '0';

    fsm_proc : process(clk)
    begin
        if rising_edge(clk) then
            strike_reg <= '0';

            if rst = '1' or start_round = '1' then
                state <= B_WAIT;
            elsif enable = '1' then
                case state is
                    when B_WAIT =>
                        if btn0_rise = '1' then
                            state <= B_HOLDING;
                        end if;

                    when B_HOLDING =>
                        if btn0_fall = '1' or btn0_level = '0' then
                            if digit_ok = '1' then
                                state <= B_SOLVED;
                            else
                                strike_reg <= '1';
                                state      <= B_WAIT;
                            end if;
                        end if;

                    when B_SOLVED =>
                        null;
                end case;
            end if;
        end if;
    end process fsm_proc;

    holding_out  <= '1' when state = B_HOLDING else '0';
    solved       <= '1' when state = B_SOLVED  else '0';
    strike_pulse <= strike_reg;

end architecture behavioral;
