--------------------------------------------------------------------------------
-- File        : rgb_pwm_ctrl.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Modules 3 & 6: PWM + RGB LED LD6)
-- Standard    : VHDL-93
-- Description : 8-bit PWM controller driving Zybo Z7-10 onboard RGB LED (LD6)
--               with calibrated duty cycles for Red, Green, Blue, Yellow,
--               White, Cyan breathing (IDLE), and Red strobe (DETONATED).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bomb_pkg.all;

entity rgb_pwm_ctrl is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        tick_100hz : in  std_logic;
        mode       : in  rgb_mode_t;
        led6_r     : out std_logic;
        led6_g     : out std_logic;
        led6_b     : out std_logic
    );
end entity rgb_pwm_ctrl;

architecture behavioral of rgb_pwm_ctrl is

    signal pwm_cnt    : unsigned(7 downto 0) := (others => '0');
    signal anim_cnt   : unsigned(5 downto 0) := (others => '0');
    signal anim_dir   : std_logic := '0'; -- '0' = brighten, '1' = dim
    signal strobe_cnt : unsigned(3 downto 0) := (others => '0');
    signal strobe_on  : std_logic := '0';

    signal duty_r, duty_g, duty_b : unsigned(7 downto 0) := (others => '0');

begin

    ----------------------------------------------------------------------------
    -- Free-Running 8-bit PWM Counter + Breathing/Strobe Animation
    ----------------------------------------------------------------------------
    pwm_anim_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                pwm_cnt    <= (others => '0');
                anim_cnt   <= (others => '0');
                anim_dir   <= '0';
                strobe_cnt <= (others => '0');
                strobe_on  <= '0';
            else
                pwm_cnt <= pwm_cnt + 1;

                if tick_100hz = '1' then
                    -- Smooth triangle wave for cyan breathing (0..63)
                    if anim_dir = '0' then
                        if anim_cnt = 63 then
                            anim_dir <= '1';
                        else
                            anim_cnt <= anim_cnt + 1;
                        end if;
                    else
                        if anim_cnt = 0 then
                            anim_dir <= '0';
                        else
                            anim_cnt <= anim_cnt - 1;
                        end if;
                    end if;

                    -- 5 Hz detonation strobe (toggle every 10 ticks = 100 ms)
                    if strobe_cnt = 9 then
                        strobe_cnt <= (others => '0');
                        strobe_on  <= not strobe_on;
                    else
                        strobe_cnt <= strobe_cnt + 1;
                    end if;
                end if;
            end if;
        end if;
    end process pwm_anim_proc;

    ----------------------------------------------------------------------------
    -- Color Duty Cycle Lookup (Calibrated for Zybo LD6 visual clarity)
    ----------------------------------------------------------------------------
    duty_proc : process(mode, anim_cnt, strobe_on)
    begin
        case mode is
            when RGB_RED =>
                duty_r <= to_unsigned(110, 8);
                duty_g <= to_unsigned(0, 8);
                duty_b <= to_unsigned(0, 8);

            when RGB_GREEN =>
                duty_r <= to_unsigned(0, 8);
                duty_g <= to_unsigned(90, 8);
                duty_b <= to_unsigned(0, 8);

            when RGB_BLUE =>
                duty_r <= to_unsigned(0, 8);
                duty_g <= to_unsigned(0, 8);
                duty_b <= to_unsigned(110, 8);

            when RGB_YELLOW =>
                duty_r <= to_unsigned(115, 8);
                duty_g <= to_unsigned(65, 8);
                duty_b <= to_unsigned(0, 8);

            when RGB_WHITE =>
                duty_r <= to_unsigned(80, 8);
                duty_g <= to_unsigned(70, 8);
                duty_b <= to_unsigned(75, 8);

            when RGB_CYAN_PULSE =>
                duty_r <= to_unsigned(0, 8);
                duty_g <= resize(anim_cnt, 8);
                duty_b <= resize(anim_cnt, 8);

            when RGB_RED_STROBE =>
                if strobe_on = '1' then
                    duty_r <= to_unsigned(140, 8);
                else
                    duty_r <= to_unsigned(0, 8);
                end if;
                duty_g <= to_unsigned(0, 8);
                duty_b <= to_unsigned(0, 8);

            when others => -- RGB_OFF
                duty_r <= to_unsigned(0, 8);
                duty_g <= to_unsigned(0, 8);
                duty_b <= to_unsigned(0, 8);
        end case;
    end process duty_proc;

    ----------------------------------------------------------------------------
    -- PWM Comparators (Module 2 Dataflow)
    ----------------------------------------------------------------------------
    led6_r <= '1' when pwm_cnt < duty_r else '0';
    led6_g <= '1' when pwm_cnt < duty_g else '0';
    led6_b <= '1' when pwm_cnt < duty_b else '0';

end architecture behavioral;
