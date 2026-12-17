--------------------------------------------------------------------------------
-- File        : lfsr_rng.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Modules 2 & 3: Dataflow + Behavioral)
-- Standard    : VHDL-93
-- Description : 16-bit maximal-length LFSR (x^16 + x^14 + x^13 + x^11 + 1)
--               free-running on system clock. Latches a fresh random seed when
--               latch_en pulses (exact human press cycle of BTN0 at game start).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity lfsr_rng is
    port (
        clk      : in  std_logic;
        rst      : in  std_logic;
        latch_en : in  std_logic;
        seed_out : out std_logic_vector(15 downto 0);
        raw_lfsr : out std_logic_vector(15 downto 0)
    );
end entity lfsr_rng;

architecture rtl of lfsr_rng is

    constant INIT_LFSR : std_logic_vector(15 downto 0) := x"ACE1";

    signal lfsr_reg : std_logic_vector(15 downto 0) := INIT_LFSR;
    signal seed_reg : std_logic_vector(15 downto 0) := INIT_LFSR;
    signal feedback : std_logic;

begin

    -- Module 2 Dataflow: XOR feedback polynomial x^16 + x^14 + x^13 + x^11 + 1
    feedback <= lfsr_reg(15) xor lfsr_reg(13) xor lfsr_reg(12) xor lfsr_reg(10);

    lfsr_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                lfsr_reg <= INIT_LFSR;
                seed_reg <= INIT_LFSR;
            else
                -- Prevent all-zero lockup state
                if lfsr_reg = x"0000" then
                    lfsr_reg <= INIT_LFSR;
                else
                    lfsr_reg <= lfsr_reg(14 downto 0) & feedback;
                end if;

                if latch_en = '1' then
                    seed_reg <= lfsr_reg;
                end if;
            end if;
        end if;
    end process lfsr_proc;

    seed_out <= seed_reg;
    raw_lfsr <= lfsr_reg;

end architecture rtl;
