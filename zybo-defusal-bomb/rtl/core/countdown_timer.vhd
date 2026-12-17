--------------------------------------------------------------------------------
-- File        : countdown_timer.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Modules 2, 3 & 5: BCD Timer + Generics)
-- Standard    : VHDL-93
-- Description : Variable-speed MM:SS BCD countdown timer driven by a 100 Hz
--               strobe. Accelerates on strikes:
--                 0 strikes -> 1.00x (100 ticks/sec)
--                 1 strike  -> 1.25x ( 80 ticks/sec)
--                 2 strikes -> 1.50x ( 67 ticks/sec)
--               Also outputs active-digit match flags (0, 1, 4, 5) for Stage 2.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity countdown_timer is
    generic (
        INIT_SEC_TOTAL : integer := 180;   -- Default 03:00 (max 255 s)
        SIM_FAST_MODE  : boolean := false  -- Shortens ticks/sec for simulation
    );
    port (
        clk          : in  std_logic;
        rst          : in  std_logic;
        tick_100hz   : in  std_logic;
        load         : in  std_logic;
        run_en       : in  std_logic;
        strikes      : in  std_logic_vector(1 downto 0);
        min_tens     : out std_logic_vector(3 downto 0);
        min_ones     : out std_logic_vector(3 downto 0);
        sec_tens     : out std_logic_vector(3 downto 0);
        sec_ones     : out std_logic_vector(3 downto 0);
        sec_total    : out std_logic_vector(7 downto 0);
        has_digit_0  : out std_logic;
        has_digit_1  : out std_logic;
        has_digit_4  : out std_logic;
        has_digit_5  : out std_logic;
        time_expired : out std_logic
    );
end entity countdown_timer;

architecture behavioral of countdown_timer is

    constant INIT_MINS     : integer := INIT_SEC_TOTAL / 60;
    constant INIT_SECS     : integer := INIT_SEC_TOTAL mod 60;
    constant INIT_MIN_TENS : unsigned(3 downto 0) := to_unsigned(INIT_MINS / 10, 4);
    constant INIT_MIN_ONES : unsigned(3 downto 0) := to_unsigned(INIT_MINS mod 10, 4);
    constant INIT_SEC_TENS : unsigned(3 downto 0) := to_unsigned(INIT_SECS / 10, 4);
    constant INIT_SEC_ONES : unsigned(3 downto 0) := to_unsigned(INIT_SECS mod 10, 4);

    signal m_tens    : unsigned(3 downto 0) := INIT_MIN_TENS;
    signal m_ones    : unsigned(3 downto 0) := INIT_MIN_ONES;
    signal s_tens    : unsigned(3 downto 0) := INIT_SEC_TENS;
    signal s_ones    : unsigned(3 downto 0) := INIT_SEC_ONES;
    signal sec_rem   : unsigned(7 downto 0) := to_unsigned(INIT_SEC_TOTAL, 8);
    signal sub_cnt   : integer range 0 to 127 := 0;
    signal expired_r : std_logic := '0';

    signal ticks_per_sec : integer range 1 to 100;

begin

    ----------------------------------------------------------------------------
    -- Strike-Dependent Tick Divider Selection (Module 2 Dataflow)
    ----------------------------------------------------------------------------
    divider_sel_proc : process(strikes)
    begin
        if SIM_FAST_MODE then
            case strikes is
                when "00"   => ticks_per_sec <= 4; -- 1.00x in fast sim
                when "01"   => ticks_per_sec <= 3; -- 1.33x in fast sim
                when others => ticks_per_sec <= 2; -- 2.00x in fast sim
            end case;
        else
            case strikes is
                when "00"   => ticks_per_sec <= 100; -- 1.00x (1.00 s)
                when "01"   => ticks_per_sec <= 80;  -- 1.25x (0.80 s)
                when others => ticks_per_sec <= 67;  -- 1.50x (0.67 s)
            end case;
        end if;
    end process divider_sel_proc;

    ----------------------------------------------------------------------------
    -- Synchronous BCD Countdown Process (Module 3 Behavioral)
    ----------------------------------------------------------------------------
    timer_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' or load = '1' then
                m_tens    <= INIT_MIN_TENS;
                m_ones    <= INIT_MIN_ONES;
                s_tens    <= INIT_SEC_TENS;
                s_ones    <= INIT_SEC_ONES;
                sec_rem   <= to_unsigned(INIT_SEC_TOTAL, 8);
                sub_cnt   <= 0;
                expired_r <= '0';
            elsif run_en = '1' and expired_r = '0' then
                if tick_100hz = '1' then
                    if sub_cnt >= ticks_per_sec - 1 then
                        sub_cnt <= 0;

                        if sec_rem = 0 then
                            expired_r <= '1';
                        elsif sec_rem = 1 then
                            -- Transitioning from 00:01 -> 00:00 triggers expiry
                            m_tens    <= (others => '0');
                            m_ones    <= (others => '0');
                            s_tens    <= (others => '0');
                            s_ones    <= (others => '0');
                            sec_rem   <= (others => '0');
                            expired_r <= '1';
                        else
                            sec_rem <= sec_rem - 1;

                            -- Pure BCD borrow chain
                            if s_ones > 0 then
                                s_ones <= s_ones - 1;
                            else
                                s_ones <= to_unsigned(9, 4);
                                if s_tens > 0 then
                                    s_tens <= s_tens - 1;
                                else
                                    s_tens <= to_unsigned(5, 4);
                                    if m_ones > 0 then
                                        m_ones <= m_ones - 1;
                                    else
                                        m_ones <= to_unsigned(9, 4);
                                        if m_tens > 0 then
                                            m_tens <= m_tens - 1;
                                        end if;
                                    end if;
                                end if;
                            end if;
                        end if;
                    else
                        sub_cnt <= sub_cnt + 1;
                    end if;
                end if;
            end if;
        end if;
    end process timer_proc;

    ----------------------------------------------------------------------------
    -- Outputs & Active-Digit Flags (M:SS active digits, ignoring leading 0)
    ----------------------------------------------------------------------------
    min_tens     <= std_logic_vector(m_tens);
    min_ones     <= std_logic_vector(m_ones);
    sec_tens     <= std_logic_vector(s_tens);
    sec_ones     <= std_logic_vector(s_ones);
    sec_total    <= std_logic_vector(sec_rem);
    time_expired <= expired_r;

    has_digit_0 <= '1' when (m_ones = 0 or s_tens = 0 or s_ones = 0) else '0';
    has_digit_1 <= '1' when (m_ones = 1 or s_tens = 1 or s_ones = 1) else '0';
    has_digit_4 <= '1' when (m_ones = 4 or s_tens = 4 or s_ones = 4) else '0';
    has_digit_5 <= '1' when (m_ones = 5 or s_tens = 5 or s_ones = 5) else '0';

end architecture behavioral;
