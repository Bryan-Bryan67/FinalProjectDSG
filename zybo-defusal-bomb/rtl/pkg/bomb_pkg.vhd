--------------------------------------------------------------------------------
-- File        : bomb_pkg.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Module 5: Packages & Modularity)
-- Standard    : VHDL-93 (Vivado & GHDL compatible)
-- Description : Shared data types, state encodings, color constants, and
--               pure helper functions used across all PL modules.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package bomb_pkg is

    ----------------------------------------------------------------------------
    -- Game State Encoding (3-bit std_logic_vector for telemetry & FSM)
    ----------------------------------------------------------------------------
    subtype state_code_t is std_logic_vector(2 downto 0);

    constant ST_IDLE      : state_code_t := "000";
    constant ST_WIRES     : state_code_t := "001";
    constant ST_BUTTON    : state_code_t := "010";
    constant ST_SIMON     : state_code_t := "011";
    constant ST_MORSE     : state_code_t := "100";
    constant ST_DEFUSED   : state_code_t := "101";
    constant ST_DETONATED : state_code_t := "110";

    ----------------------------------------------------------------------------
    -- Wire & RGB Button Color Encoding (2-bit)
    ----------------------------------------------------------------------------
    subtype color_t is std_logic_vector(1 downto 0);

    constant COL_RED    : color_t := "00";
    constant COL_BLUE   : color_t := "01";
    constant COL_YELLOW : color_t := "10";
    constant COL_WHITE  : color_t := "11";

    ----------------------------------------------------------------------------
    -- RGB LED Display Mode Encoding (3-bit for rgb_pwm_ctrl)
    ----------------------------------------------------------------------------
    subtype rgb_mode_t is std_logic_vector(2 downto 0);

    constant RGB_OFF        : rgb_mode_t := "000";
    constant RGB_RED        : rgb_mode_t := "001";
    constant RGB_GREEN      : rgb_mode_t := "010";
    constant RGB_BLUE       : rgb_mode_t := "011";
    constant RGB_YELLOW     : rgb_mode_t := "100";
    constant RGB_WHITE      : rgb_mode_t := "101";
    constant RGB_CYAN_PULSE : rgb_mode_t := "110"; -- IDLE breathing / ready
    constant RGB_RED_STROBE : rgb_mode_t := "111"; -- DETONATED alarm strobe

    ----------------------------------------------------------------------------
    -- Black Box BRAM Event Log Codes (3-bit)
    ----------------------------------------------------------------------------
    subtype event_code_t is std_logic_vector(2 downto 0);

    constant EVT_NONE         : event_code_t := "000";
    constant EVT_GAME_START   : event_code_t := "001";
    constant EVT_STAGE_SOLVED : event_code_t := "010";
    constant EVT_STRIKE       : event_code_t := "011";
    constant EVT_DEFUSED      : event_code_t := "100";
    constant EVT_BOOM_STRIKES : event_code_t := "101";
    constant EVT_BOOM_TIME    : event_code_t := "110";

    ----------------------------------------------------------------------------
    -- Default Countdown Timer (03:00 = 180 seconds)
    ----------------------------------------------------------------------------
    constant DEFAULT_MIN_TENS : unsigned(3 downto 0) := to_unsigned(0, 4);
    constant DEFAULT_MIN_ONES : unsigned(3 downto 0) := to_unsigned(3, 4);
    constant DEFAULT_SEC_TENS : unsigned(3 downto 0) := to_unsigned(0, 4);
    constant DEFAULT_SEC_ONES : unsigned(3 downto 0) := to_unsigned(0, 4);
    constant MAX_STRIKES      : integer := 3;

    ----------------------------------------------------------------------------
    -- Pure Helper Functions (Module 5: Subprograms)
    ----------------------------------------------------------------------------
    -- Count how many of the 4 wires (8-bit vector) match a target 2-bit color.
    function count_wire_color (
        wires  : std_logic_vector(7 downto 0);
        target : color_t
    ) return integer;

    -- Return the highest index (3 down to 0) of a wire matching target color.
    function find_last_wire_of_color (
        wires  : std_logic_vector(7 downto 0);
        target : color_t
    ) return std_logic_vector;

    -- Remap a flashed Simon LED index (0..3) to expected BTN index based on strikes.
    function simon_remap (
        led_idx : std_logic_vector(1 downto 0);
        strikes : std_logic_vector(1 downto 0)
    ) return std_logic_vector;

    -- Pack a 16-bit Black Box event log word.
    function pack_event_word (
        evt     : event_code_t;
        stage   : state_code_t;
        strikes : std_logic_vector(1 downto 0);
        sec_rem : std_logic_vector(7 downto 0)
    ) return std_logic_vector;

end package bomb_pkg;

package body bomb_pkg is

    function count_wire_color (
        wires  : std_logic_vector(7 downto 0);
        target : color_t
    ) return integer is
        variable cnt : integer range 0 to 4 := 0;
    begin
        if wires(1 downto 0) = target then cnt := cnt + 1; end if;
        if wires(3 downto 2) = target then cnt := cnt + 1; end if;
        if wires(5 downto 4) = target then cnt := cnt + 1; end if;
        if wires(7 downto 6) = target then cnt := cnt + 1; end if;
        return cnt;
    end function count_wire_color;

    function find_last_wire_of_color (
        wires  : std_logic_vector(7 downto 0);
        target : color_t
    ) return std_logic_vector is
    begin
        if wires(7 downto 6) = target then
            return "11";
        elsif wires(5 downto 4) = target then
            return "10";
        elsif wires(3 downto 2) = target then
            return "01";
        else
            return "00";
        end if;
    end function find_last_wire_of_color;

    function simon_remap (
        led_idx : std_logic_vector(1 downto 0);
        strikes : std_logic_vector(1 downto 0)
    ) return std_logic_vector is
    begin
        case strikes is
            when "00" => -- 0 Strikes: 0->1, 1->0, 2->3, 3->2
                case led_idx is
                    when "00"   => return "01";
                    when "01"   => return "00";
                    when "10"   => return "11";
                    when others => return "10";
                end case;
            when "01" => -- 1 Strike: 0->3, 1->2, 2->1, 3->0
                case led_idx is
                    when "00"   => return "11";
                    when "01"   => return "10";
                    when "10"   => return "01";
                    when others => return "00";
                end case;
            when others => -- 2+ Strikes: 0->2, 1->3, 2->0, 3->1
                case led_idx is
                    when "00"   => return "10";
                    when "01"   => return "11";
                    when "10"   => return "00";
                    when others => return "01";
                end case;
        end case;
    end function simon_remap;

    function pack_event_word (
        evt     : event_code_t;
        stage   : state_code_t;
        strikes : std_logic_vector(1 downto 0);
        sec_rem : std_logic_vector(7 downto 0)
    ) return std_logic_vector is
    begin
        return evt & stage & strikes & sec_rem;
    end function pack_event_word;

end package body bomb_pkg;
