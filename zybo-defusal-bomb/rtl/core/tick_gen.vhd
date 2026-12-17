--------------------------------------------------------------------------------
-- File        : tick_gen.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb (100% Pure VHDL)
-- Course      : Digital System Design (Module 3 & 5: Parameterized Clock Divider)
-- Standard    : VHDL-93
-- Description : Generates a single-cycle 100 Hz strobe (10 ms period) from the
--               Zybo Z7-10 125 MHz onboard clock for pure-RTL synthesis without
--               requiring a Vivado Block Design.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tick_gen is
    generic (
        CLK_FREQ_HZ : integer := 125000000; -- 125 MHz Zybo Z7-10 sys_clk
        TICK_HZ     : integer := 100        -- 100 Hz (10 ms strobe)
    );
    port (
        clk      : in  std_logic;
        rst      : in  std_logic;
        tick_out : out std_logic
    );
end entity tick_gen;

architecture behavioral of tick_gen is

    constant MAX_COUNT : integer := (CLK_FREQ_HZ / TICK_HZ) - 1;
    signal cnt         : integer range 0 to MAX_COUNT := 0;
    signal tick_reg    : std_logic := '0';

begin

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                cnt      <= 0;
                tick_reg <= '0';
            else
                if cnt >= MAX_COUNT then
                    cnt      <= 0;
                    tick_reg <= '1';
                else
                    cnt      <= cnt + 1;
                    tick_reg <= '0';
                end if;
            end if;
        end if;
    end process;

    tick_out <= tick_reg;

end architecture behavioral;
