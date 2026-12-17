--------------------------------------------------------------------------------
-- File        : event_log_bram.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Module 8: Simple Dual-Port BRAM)
-- Standard    : VHDL-93
-- Description : Generic Simple Dual-Port Block RAM with separate write enable
--               (we) and read enable (re) implementing the Bomb "Black Box"
--               Event Logger. Directly applies Module 8 BRAM inference style
--               (ram_style = "block", synchronous read with hold value).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity event_log_bram is
    generic (
        DATA_WIDTH : integer := 16;
        ADDR_WIDTH : integer := 6 -- 64 logged events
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
end entity event_log_bram;

architecture rtl of event_log_bram is

    constant RAM_DEPTH : integer := 2**ADDR_WIDTH;
    type ram_type is array (integer range 0 to RAM_DEPTH - 1) of std_logic_vector(DATA_WIDTH - 1 downto 0);
    signal ram      : ram_type := (others => (others => '0'));
    signal dout_reg : std_logic_vector(DATA_WIDTH - 1 downto 0) := (others => '0');

    -- Force Vivado Synthesis to infer dedicated physical Block RAM (RAMB18E1)
    attribute ram_style : string;
    attribute ram_style of ram : signal is "block";

begin

    process(clk)
    begin
        if rising_edge(clk) then
            if we = '1' then
                ram(to_integer(unsigned(waddr))) <= din;
            end if;

            if re = '1' then
                dout_reg <= ram(to_integer(unsigned(raddr)));
            end if;
        end if;
    end process;

    dout <= dout_reg;

end architecture rtl;
