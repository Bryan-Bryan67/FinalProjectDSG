--------------------------------------------------------------------------------
-- File        : input_conditioner.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Modules 6 & 7: Debounce, Edge & Custom IP)
-- Standard    : VHDL-93
-- Description : 2-FF synchronizer, tick-based debouncer, single-cycle rising/
--               falling edge detector for BTN[3:0] and SW[3:0], plus a 2-second
--               long-press Global Reset detector on BTN3.
--               Ready to package as Custom IP in Vivado (Tools -> Package IP).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity input_conditioner is
    generic (
        DEBOUNCE_TICKS : integer := 2;   -- 2 * 10 ms = 20 ms at 100 Hz
        HOLD_RST_TICKS : integer := 200  -- 200 * 10 ms = 2.0 s hold on BTN3
    );
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        tick_100hz : in  std_logic;
        btn_raw    : in  std_logic_vector(3 downto 0);
        sw_raw     : in  std_logic_vector(3 downto 0);
        btn_level  : out std_logic_vector(3 downto 0);
        btn_rise   : out std_logic_vector(3 downto 0);
        btn_fall   : out std_logic_vector(3 downto 0);
        sw_level   : out std_logic_vector(3 downto 0);
        sw_change  : out std_logic_vector(3 downto 0);
        hold_rst   : out std_logic
    );
end entity input_conditioner;

architecture behavioral of input_conditioner is

    type cnt_array_t is array (0 to 3) of integer range 0 to 15;

    -- 2-FF Synchronizer registers (prevent metastability)
    signal btn_sync1, btn_sync2 : std_logic_vector(3 downto 0) := (others => '0');
    signal sw_sync1,  sw_sync2  : std_logic_vector(3 downto 0) := (others => '0');

    -- Debounced state and previous-cycle state for edge detection
    signal btn_stable, btn_prev : std_logic_vector(3 downto 0) := (others => '0');
    signal sw_stable,  sw_prev  : std_logic_vector(3 downto 0) := (others => '0');

    signal btn_cnt : cnt_array_t := (others => 0);
    signal sw_cnt  : cnt_array_t := (others => 0);

    -- BTN3 long-press reset counter
    signal hold_cnt     : integer range 0 to 255 := 0;
    signal hold_rst_reg : std_logic := '0';

begin

    ----------------------------------------------------------------------------
    -- Synchronizer + Debouncer + Edge Detector Process
    ----------------------------------------------------------------------------
    cond_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                btn_sync1    <= (others => '0');
                btn_sync2    <= (others => '0');
                sw_sync1     <= sw_raw;
                sw_sync2     <= sw_raw;
                btn_stable   <= (others => '0');
                btn_prev     <= (others => '0');
                sw_stable    <= sw_raw;
                sw_prev      <= sw_raw;
                btn_cnt      <= (others => 0);
                sw_cnt       <= (others => 0);
                hold_cnt     <= 0;
                hold_rst_reg <= '0';
            else
                -- Stage 1 & 2: 2-FF Synchronizers
                btn_sync1 <= btn_raw;
                btn_sync2 <= btn_sync1;
                sw_sync1  <= sw_raw;
                sw_sync2  <= sw_sync1;

                -- Save previous debounced state every clock for 1-cycle edges
                btn_prev <= btn_stable;
                sw_prev  <= sw_stable;

                -- Debounce sampling on 100 Hz strobe
                if tick_100hz = '1' then
                    for i in 0 to 3 loop
                        -- Button debounce
                        if btn_sync2(i) /= btn_stable(i) then
                            if btn_cnt(i) >= DEBOUNCE_TICKS - 1 then
                                btn_stable(i) <= btn_sync2(i);
                                btn_cnt(i)    <= 0;
                            else
                                btn_cnt(i) <= btn_cnt(i) + 1;
                            end if;
                        else
                            btn_cnt(i) <= 0;
                        end if;

                        -- Switch debounce
                        if sw_sync2(i) /= sw_stable(i) then
                            if sw_cnt(i) >= DEBOUNCE_TICKS - 1 then
                                sw_stable(i) <= sw_sync2(i);
                                sw_cnt(i)    <= 0;
                            else
                                sw_cnt(i) <= sw_cnt(i) + 1;
                            end if;
                        else
                            sw_cnt(i) <= 0;
                        end if;
                    end loop;

                    -- BTN3 2-second hold reset detector
                    if btn_stable(3) = '1' then
                        if hold_cnt >= HOLD_RST_TICKS then
                            hold_rst_reg <= '1';
                        else
                            hold_cnt     <= hold_cnt + 1;
                            hold_rst_reg <= '0';
                        end if;
                    else
                        hold_cnt     <= 0;
                        hold_rst_reg <= '0';
                    end if;
                end if;
            end if;
        end if;
    end process cond_proc;

    ----------------------------------------------------------------------------
    -- Concurrent Dataflow Outputs (Module 2)
    ----------------------------------------------------------------------------
    btn_level <= btn_stable;
    btn_rise  <= btn_stable and (not btn_prev);
    btn_fall  <= (not btn_stable) and btn_prev;

    sw_level  <= sw_stable;
    sw_change <= sw_stable xor sw_prev;

    hold_rst  <= hold_rst_reg;

end architecture behavioral;
