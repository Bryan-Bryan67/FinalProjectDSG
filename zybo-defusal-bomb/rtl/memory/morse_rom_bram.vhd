--------------------------------------------------------------------------------
-- File        : morse_rom_bram.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Module 8: Memory Systems & Block RAM)
-- Standard    : VHDL-93
-- Description : 256 x 8-bit synchronous ROM storing 8 International Morse Code
--               words (32 time-slots per word). Forced into physical Block RAM
--               (RAMB18E1) via ram_style attribute + synchronous read with re.
--               Address format : addr(7 downto 5) = word_id (0..7)
--                                addr(4 downto 0) = slot_idx (0..31)
--               Data format    : dout(7 downto 4) = 4-bit disarm SW code
--                                dout(0)          = Morse LED pulse ('1'=ON)
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity morse_rom_bram is
    port (
        clk  : in  std_logic;
        re   : in  std_logic;
        addr : in  std_logic_vector(7 downto 0);
        dout : out std_logic_vector(7 downto 0)
    );
end entity morse_rom_bram;

architecture rtl of morse_rom_bram is

    type rom_type is array (0 to 255) of std_logic_vector(7 downto 0);

    -- Elaboration-time ROM initialization function (Module 8 Section 4.1c)
    function init_morse_rom return rom_type is
        type pattern_arr_t is array (0 to 7) of std_logic_vector(31 downto 0);
        type code_arr_t    is array (0 to 7) of std_logic_vector(3 downto 0);

        -- Slot 0 is bit 31 (leftmost), Slot 31 is bit 0 (rightmost)
        constant PATTERNS : pattern_arr_t := (
            0 => "10101000111011101110001010100000", -- SOS: ... --- ...
            1 => "10111010001000111010100000000000", -- RED: .-. . -..
            2 => "11101011101000101011100011100000", -- CUT: -.-. ..- -
            3 => "10111000101110100011101110000000", -- ARM: .- .-. --
            4 => "11101010100010100011100000000000", -- BIT: -... .. -
            5 => "10101010001000111010101110000000", -- HEX: .... . -..-
            6 => "10111010001010111000111010000000", -- RUN: .-. ..- -.
            7 => "10001110100011101010000000000000"  -- END: . -. -..
        );

        constant CODES : code_arr_t := (
            0 => "0011", -- SOS -> 3.515 MHz
            1 => "0101", -- RED -> 3.525 MHz
            2 => "0110", -- CUT -> 3.535 MHz
            3 => "1001", -- ARM -> 3.545 MHz
            4 => "1010", -- BIT -> 3.555 MHz
            5 => "1100", -- HEX -> 3.565 MHz
            6 => "1101", -- RUN -> 3.575 MHz
            7 => "1111"  -- END -> 3.595 MHz
        );

        variable tmp : rom_type := (others => (others => '0'));
    begin
        for w in 0 to 7 loop
            for s in 0 to 31 loop
                tmp(w * 32 + s) := CODES(w) & "000" & PATTERNS(w)(31 - s);
            end loop;
        end loop;
        return tmp;
    end function init_morse_rom;

    signal rom      : rom_type := init_morse_rom;
    signal dout_reg : std_logic_vector(7 downto 0) := (others => '0');

    -- Force Vivado to map this ROM into dedicated Block RAM (RAMB18E1)
    attribute ram_style : string;
    attribute ram_style of rom : signal is "block";

begin

    -- Synchronous Read (1-cycle latency, hold value when re = '0')
    process(clk)
    begin
        if rising_edge(clk) then
            if re = '1' then
                dout_reg <= rom(to_integer(unsigned(addr)));
            end if;
        end if;
    end process;

    dout <= dout_reg;

end architecture rtl;
