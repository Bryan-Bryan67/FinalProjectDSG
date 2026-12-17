--------------------------------------------------------------------------------
-- File        : mod_simon.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb
-- Course      : Digital System Design (Modules 3 & 5: FSM + Package Function)
-- Standard    : VHDL-93
-- Description : Stage 3 (Simon Says) puzzle module.
--               Flashes a growing 4-step LED sequence (lengths 1..4) on LD0-3.
--               Player inputs translated buttons on BTN0-3 using simon_remap()
--               which shifts dynamically based on current strike count.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bomb_pkg.all;

entity mod_simon is
    generic (
        SIM_FAST_MODE : boolean := false
    );
    port (
        clk          : in  std_logic;
        rst          : in  std_logic;
        enable       : in  std_logic;
        start_round  : in  std_logic;
        tick_100hz   : in  std_logic;
        seq_flat     : in  std_logic_vector(7 downto 0); -- 4 steps x 2 bits
        strikes      : in  std_logic_vector(1 downto 0);
        btn_rise     : in  std_logic_vector(3 downto 0);
        led_out      : out std_logic_vector(3 downto 0);
        sub_stage    : out std_logic_vector(1 downto 0);
        solved       : out std_logic;
        strike_pulse : out std_logic
    );
end entity mod_simon;

architecture behavioral of mod_simon is

    type simon_state_t is (S_PAUSE, S_SHOW_ON, S_SHOW_OFF, S_WAIT_IN, S_SOLVED);

    signal state      : simon_state_t := S_PAUSE;
    signal stage_idx  : integer range 0 to 3 := 0; -- 0=len1 .. 3=len4
    signal show_idx   : integer range 0 to 3 := 0;
    signal in_idx     : integer range 0 to 3 := 0;
    signal timer_cnt  : integer range 0 to 511 := 0;
    signal strike_reg : std_logic := '0';

    signal cur_show_led : std_logic_vector(1 downto 0);
    signal cur_in_led   : std_logic_vector(1 downto 0);
    signal expected_btn : std_logic_vector(1 downto 0);

    function get_step(
        flat : std_logic_vector(7 downto 0);
        idx  : integer range 0 to 3
    ) return std_logic_vector is
    begin
        case idx is
            when 0 => return flat(1 downto 0);
            when 1 => return flat(3 downto 2);
            when 2 => return flat(5 downto 4);
            when 3 => return flat(7 downto 6);
        end case;
    end function get_step;

begin

    cur_show_led <= get_step(seq_flat, show_idx);
    cur_in_led   <= get_step(seq_flat, in_idx);
    expected_btn <= simon_remap(cur_in_led, strikes);

    fsm_proc : process(clk)
        variable on_ticks     : integer;
        variable off_ticks    : integer;
        variable pause_ticks  : integer;
        variable replay_ticks : integer;
        variable exp_onehot   : std_logic_vector(3 downto 0);
    begin
        if SIM_FAST_MODE then
            on_ticks     := 2;
            off_ticks    := 1;
            pause_ticks  := 6;
            replay_ticks := 40;
        else
            on_ticks     := 40;  -- 0.40 s LED ON
            off_ticks    := 25;  -- 0.25 s gap
            pause_ticks  := 50;  -- 0.50 s pause before sequence
            replay_ticks := 350; -- 3.50 s idle auto-replay
        end if;

        if rising_edge(clk) then
            strike_reg <= '0';

            if rst = '1' or start_round = '1' then
                state     <= S_PAUSE;
                stage_idx <= 0;
                show_idx  <= 0;
                in_idx    <= 0;
                timer_cnt <= 0;
            elsif enable = '1' then
                case state is
                    when S_PAUSE =>
                        if tick_100hz = '1' then
                            if timer_cnt >= pause_ticks - 1 then
                                timer_cnt <= 0;
                                show_idx  <= 0;
                                state     <= S_SHOW_ON;
                            else
                                timer_cnt <= timer_cnt + 1;
                            end if;
                        end if;

                    when S_SHOW_ON =>
                        if tick_100hz = '1' then
                            if timer_cnt >= on_ticks - 1 then
                                timer_cnt <= 0;
                                state     <= S_SHOW_OFF;
                            else
                                timer_cnt <= timer_cnt + 1;
                            end if;
                        end if;

                    when S_SHOW_OFF =>
                        if tick_100hz = '1' then
                            if timer_cnt >= off_ticks - 1 then
                                timer_cnt <= 0;
                                if show_idx < stage_idx then
                                    show_idx <= show_idx + 1;
                                    state    <= S_SHOW_ON;
                                else
                                    in_idx <= 0;
                                    state  <= S_WAIT_IN;
                                end if;
                            else
                                timer_cnt <= timer_cnt + 1;
                            end if;
                        end if;

                    when S_WAIT_IN =>
                        if btn_rise /= "0000" then
                            timer_cnt  <= 0;
                            exp_onehot := "0000";
                            exp_onehot(to_integer(unsigned(expected_btn))) := '1';

                            if btn_rise = exp_onehot then
                                if in_idx = stage_idx then
                                    if stage_idx = 3 then
                                        state <= S_SOLVED;
                                    else
                                        stage_idx <= stage_idx + 1;
                                        show_idx  <= 0;
                                        in_idx    <= 0;
                                        state     <= S_PAUSE;
                                    end if;
                                else
                                    in_idx <= in_idx + 1;
                                end if;
                            else
                                strike_reg <= '1';
                                in_idx     <= 0;
                                show_idx   <= 0;
                                state      <= S_PAUSE;
                            end if;
                        elsif tick_100hz = '1' then
                            if timer_cnt >= replay_ticks - 1 then
                                timer_cnt <= 0;
                                show_idx  <= 0;
                                in_idx    <= 0;
                                state     <= S_SHOW_ON;
                            else
                                timer_cnt <= timer_cnt + 1;
                            end if;
                        end if;

                    when S_SOLVED =>
                        null;
                end case;
            else
                -- Keep counters cleanly parked when stage is not active
                if state /= S_SOLVED then
                    state     <= S_PAUSE;
                    show_idx  <= 0;
                    in_idx    <= 0;
                    timer_cnt <= 0;
                end if;
            end if;
        end if;
    end process fsm_proc;

    -- Drive LED output only during S_SHOW_ON
    led_proc : process(state, cur_show_led)
    begin
        led_out <= "0000";
        if state = S_SHOW_ON then
            case cur_show_led is
                when "00"   => led_out <= "0001";
                when "01"   => led_out <= "0010";
                when "10"   => led_out <= "0100";
                when others => led_out <= "1000";
            end case;
        end if;
    end process led_proc;

    sub_stage    <= std_logic_vector(to_unsigned(stage_idx, 2));
    solved       <= '1' when state = S_SOLVED else '0';
    strike_pulse <= strike_reg;

end architecture behavioral;
