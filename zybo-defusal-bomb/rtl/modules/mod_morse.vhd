--------------------------------------------------------------------------------
-- File        : mod_morse.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Modules 5 & 8: Structural + BRAM ROM)
-- Standard    : VHDL-93
-- Description : Stage 4 (Morse Code) puzzle module.
--               Instantiates morse_rom_bram, streams the 32-slot Morse word
--               at 250 ms per unit to morse_led, and compares SW[3:0] against
--               the BRAM-stored disarm code on BTN0 press.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mod_morse is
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
end entity mod_morse;

architecture rtl of mod_morse is

    component morse_rom_bram is
        port (
            clk  : in  std_logic;
            re   : in  std_logic;
            addr : in  std_logic_vector(7 downto 0);
            dout : out std_logic_vector(7 downto 0)
        );
    end component;

    for all : morse_rom_bram use entity work.morse_rom_bram;

    signal slot_idx   : unsigned(4 downto 0) := (others => '0');
    signal unit_cnt   : integer range 0 to 31 := 0;
    signal rom_addr   : std_logic_vector(7 downto 0);
    signal rom_dout   : std_logic_vector(7 downto 0);
    signal rom_valid  : std_logic := '0'; -- Tracks 1-cycle BRAM read latency
    signal solved_reg : std_logic := '0';
    signal strike_reg : std_logic := '0';

begin

    rom_addr <= word_id & std_logic_vector(slot_idx);

    -- Module 5 Structural Instantiation of Module 8 BRAM ROM
    u_morse_rom : morse_rom_bram
        port map (
            clk  => clk,
            re   => enable,
            addr => rom_addr,
            dout => rom_dout
        );

    morse_proc : process(clk)
        variable unit_ticks : integer;
    begin
        if SIM_FAST_MODE then
            unit_ticks := 1;
        else
            unit_ticks := 25; -- 25 * 10 ms = 250 ms per Morse time unit
        end if;

        if rising_edge(clk) then
            strike_reg <= '0';

            if rst = '1' or start_round = '1' then
                slot_idx   <= (others => '0');
                unit_cnt   <= 0;
                rom_valid  <= '0';
                solved_reg <= '0';
            elsif enable = '1' and solved_reg = '0' then
                -- BRAM output becomes valid 1 clock cycle after enable = '1'
                rom_valid <= '1';

                -- Advance Morse slot every unit_ticks of 100 Hz strobe
                if tick_100hz = '1' then
                    if unit_cnt >= unit_ticks - 1 then
                        unit_cnt <= 0;
                        slot_idx <= slot_idx + 1; -- Wraps 31 -> 0 continuously
                    else
                        unit_cnt <= unit_cnt + 1;
                    end if;
                end if;

                -- Submit answer on BTN0 rising edge once BRAM output is valid
                if btn0_rise = '1' and rom_valid = '1' then
                    if sw_level = rom_dout(7 downto 4) then
                        solved_reg <= '1';
                    else
                        strike_reg <= '1';
                    end if;
                end if;
            else
                rom_valid <= '0';
                slot_idx  <= (others => '0');
                unit_cnt  <= 0;
            end if;
        end if;
    end process morse_proc;

    morse_led    <= rom_dout(0) when (enable = '1' and rom_valid = '1' and solved_reg = '0') else '0';
    solved       <= solved_reg;
    strike_pulse <= strike_reg;

end architecture rtl;
