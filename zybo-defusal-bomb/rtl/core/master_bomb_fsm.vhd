--------------------------------------------------------------------------------
-- File        : master_bomb_fsm.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb (100% Pure VHDL)
-- Course      : Digital System Design (Module 3: Hierarchical Master FSM)
-- Standard    : VHDL-93
-- Description : Top-level Bomb Controller FSM designed for 100% standalone
--               Zybo Z7-10 operation (no PC screen or C code required):
--                 - Stage 1 (Wires): Auto-scans Wire 0..3 colors on LD0-3 + LD6
--                   plus a GREEN LD6 slot displaying 4-bit Serial on LD0-3.
--                   Hold BTN1 to freeze scanner on the current slot!
--                 - Stage 2 (Button): Displays live BCD sec_ones on LD0-3;
--                   hold BTN0 to reveal secret color on LD6.
--                 - Stage 3 (Simon): Flashes sequence on LD0-3; LD6 shows
--                   current strike color (Green=0, Yellow=1, Red=2).
--                 - Stage 4 (Morse): LD3 + LD6 blink BRAM Morse word.
--                 - Hold BTN2 (Stages 1/2/4): Peek 4-LED time bar + strike RGB.
--                 - End screen (DEFUSED/DETONATED): Tap BTN1 to replay Black Box
--                   BRAM event log entries on LD0-3 & LD6; tap BTN2 for IDLE.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bomb_pkg.all;

entity master_bomb_fsm is
    generic (
        SIM_FAST_MODE : boolean := false
    );
    port (
        clk            : in  std_logic;
        rst            : in  std_logic;
        tick_100hz     : in  std_logic;
        btn_level      : in  std_logic_vector(3 downto 0);
        btn_rise       : in  std_logic_vector(3 downto 0);
        -- Seed parameters for standalone visual feedback
        serial_id      : in  std_logic_vector(3 downto 0);
        wire_colors    : in  std_logic_vector(7 downto 0);
        btn_color      : in  color_t;
        -- Timer interface
        time_expired   : in  std_logic;
        sec_ones       : in  std_logic_vector(3 downto 0);
        sec_total      : in  std_logic_vector(7 downto 0);
        -- Puzzle status inputs
        wires_solved   : in  std_logic;
        wires_strike   : in  std_logic;
        button_solved  : in  std_logic;
        button_strike  : in  std_logic;
        button_holding : in  std_logic;
        simon_solved   : in  std_logic;
        simon_strike   : in  std_logic;
        simon_led      : in  std_logic_vector(3 downto 0);
        morse_solved   : in  std_logic;
        morse_strike   : in  std_logic;
        morse_led      : in  std_logic;
        -- Control outputs
        start_round    : out std_logic;
        timer_run_en   : out std_logic;
        en_wires       : out std_logic;
        en_button      : out std_logic;
        en_simon       : out std_logic;
        en_morse       : out std_logic;
        -- Status outputs
        state_code     : out state_code_t;
        strikes_out    : out std_logic_vector(1 downto 0);
        solved_mask    : out std_logic_vector(3 downto 0);
        -- Board LED & RGB outputs
        led_out        : out std_logic_vector(3 downto 0);
        rgb_mode       : out rgb_mode_t;
        -- Black Box BRAM write & standalone replay read interface
        log_we         : out std_logic;
        log_waddr      : out std_logic_vector(5 downto 0);
        log_din        : out std_logic_vector(15 downto 0);
        log_re         : out std_logic;
        log_raddr      : out std_logic_vector(5 downto 0);
        log_dout       : in  std_logic_vector(15 downto 0);
        log_count      : out std_logic_vector(5 downto 0)
    );
end entity master_bomb_fsm;

architecture behavioral of master_bomb_fsm is

    signal state        : state_code_t := ST_IDLE;
    signal strikes_reg  : unsigned(1 downto 0) := (others => '0');
    signal solved_reg   : std_logic_vector(3 downto 0) := (others => '0');
    signal start_reg    : std_logic := '0';

    -- Black Box BRAM writer & hardware replay reader
    signal log_we_reg    : std_logic := '0';
    signal log_wptr      : unsigned(5 downto 0) := (others => '0');
    signal log_waddr_reg : unsigned(5 downto 0) := (others => '0');
    signal log_din_reg   : std_logic_vector(15 downto 0) := (others => '0');
    signal replay_active : std_logic := '0';
    signal replay_addr   : unsigned(5 downto 0) := (others => '0');
    signal log_re_reg    : std_logic := '0';

    -- Visual animation & Stage 1 wire-scanner counters
    signal blink_cnt        : integer range 0 to 63 := 0;
    signal blink_bit        : std_logic := '0';
    signal chase_idx        : unsigned(1 downto 0) := (others => '0');
    signal strike_flash_cnt : integer range 0 to 63 := 0;
    signal wire_scan_slot   : integer range 0 to 4 := 0; -- 0..3=Wire, 4=Serial
    signal wire_scan_cnt    : integer range 0 to 255 := 0;

    signal active_strike : std_logic;

    -- Helper: map 2-bit wire/button color to 3-bit rgb_mode_t
    function color_to_rgb(c : color_t) return rgb_mode_t is
    begin
        case c is
            when COL_RED    => return RGB_RED;
            when COL_BLUE   => return RGB_BLUE;
            when COL_YELLOW => return RGB_YELLOW;
            when others     => return RGB_WHITE;
        end case;
    end function color_to_rgb;

    -- Helper: map strike count to Green / Yellow / Red
    function strikes_to_rgb(s : unsigned(1 downto 0)) return rgb_mode_t is
    begin
        case s is
            when "00"   => return RGB_GREEN;
            when "01"   => return RGB_YELLOW;
            when others => return RGB_RED;
        end case;
    end function strikes_to_rgb;

begin

    active_strike <= wires_strike  when state = ST_WIRES  else
                     button_strike when state = ST_BUTTON else
                     simon_strike  when state = ST_SIMON  else
                     morse_strike  when state = ST_MORSE  else
                     '0';

    ----------------------------------------------------------------------------
    -- Master Bomb State Machine + Wire Scanner + Black Box BRAM Controller
    ----------------------------------------------------------------------------
    fsm_proc : process(clk)
        variable next_strikes : unsigned(1 downto 0);
        variable flash_dur    : integer;
        variable scan_ticks   : integer;
    begin
        if SIM_FAST_MODE then
            flash_dur  := 2;
            scan_ticks := 2;
        else
            flash_dur  := 45;  -- 0.45 s red strike strobe
            scan_ticks := 120; -- 1.20 s per wire/serial inspection slot
        end if;

        if rising_edge(clk) then
            start_reg  <= '0';
            log_we_reg <= '0';
            log_re_reg <= '0';

            if rst = '1' then
                state            <= ST_IDLE;
                strikes_reg      <= (others => '0');
                solved_reg       <= (others => '0');
                log_wptr         <= (others => '0');
                log_waddr_reg    <= (others => '0');
                log_din_reg      <= (others => '0');
                replay_active    <= '0';
                replay_addr      <= (others => '0');
                blink_cnt        <= 0;
                blink_bit        <= '0';
                chase_idx        <= (others => '0');
                strike_flash_cnt <= 0;
                wire_scan_slot   <= 0;
                wire_scan_cnt    <= 0;
            else
                -- Visual tick animations (2 Hz blink & chase)
                if tick_100hz = '1' then
                    if blink_cnt >= 24 then
                        blink_cnt <= 0;
                        blink_bit <= not blink_bit;
                        chase_idx <= chase_idx + 1;
                    else
                        blink_cnt <= blink_cnt + 1;
                    end if;

                    if strike_flash_cnt > 0 then
                        strike_flash_cnt <= strike_flash_cnt - 1;
                    end if;

                    -- Stage 1 auto-scanning wire inspector (hold BTN1 to freeze)
                    if state = ST_WIRES then
                        if btn_level(1) = '0' then
                            if wire_scan_cnt >= scan_ticks - 1 then
                                wire_scan_cnt <= 0;
                                if wire_scan_slot = 4 then
                                    wire_scan_slot <= 0;
                                else
                                    wire_scan_slot <= wire_scan_slot + 1;
                                end if;
                            else
                                wire_scan_cnt <= wire_scan_cnt + 1;
                            end if;
                        end if;
                    else
                        wire_scan_slot <= 0;
                        wire_scan_cnt  <= 0;
                    end if;
                end if;

                case state is
                    when ST_IDLE =>
                        replay_active <= '0';
                        replay_addr   <= (others => '0');

                        if btn_rise(0) = '1' then
                            start_reg      <= '1';
                            strikes_reg    <= (others => '0');
                            solved_reg     <= (others => '0');
                            wire_scan_slot <= 0;
                            wire_scan_cnt  <= 0;
                            state          <= ST_WIRES;

                            -- Log GAME_START at BRAM address 0
                            log_we_reg    <= '1';
                            log_waddr_reg <= (others => '0');
                            log_din_reg   <= pack_event_word(EVT_GAME_START, ST_WIRES, "00", sec_total);
                            log_wptr      <= to_unsigned(1, 6);
                        end if;

                    when ST_WIRES | ST_BUTTON | ST_SIMON | ST_MORSE =>
                        -- Wait 1 cycle while start_reg reloads timer, LFSR & clears puzzles
                        if start_reg = '0' then
                            -- Priority 1: Timer expiry -> DETONATED
                            if time_expired = '1' then
                                state         <= ST_DETONATED;
                                replay_active <= '0';
                                log_we_reg    <= '1';
                                log_waddr_reg <= log_wptr;
                                log_din_reg   <= pack_event_word(EVT_BOOM_TIME, state, std_logic_vector(strikes_reg), sec_total);
                                if log_wptr < 63 then
                                    log_wptr <= log_wptr + 1;
                                end if;

                            -- Priority 2: Strike from active module
                            elsif active_strike = '1' then
                                strike_flash_cnt <= flash_dur;
                                if strikes_reg = "10" then
                                    strikes_reg   <= "11";
                                    state         <= ST_DETONATED;
                                    replay_active <= '0';
                                    log_we_reg    <= '1';
                                    log_waddr_reg <= log_wptr;
                                    log_din_reg   <= pack_event_word(EVT_BOOM_STRIKES, state, "11", sec_total);
                                    if log_wptr < 63 then
                                        log_wptr <= log_wptr + 1;
                                    end if;
                                else
                                    next_strikes  := strikes_reg + 1;
                                    strikes_reg   <= next_strikes;
                                    log_we_reg    <= '1';
                                    log_waddr_reg <= log_wptr;
                                    log_din_reg   <= pack_event_word(EVT_STRIKE, state, std_logic_vector(next_strikes), sec_total);
                                    if log_wptr < 63 then
                                        log_wptr <= log_wptr + 1;
                                    end if;
                                end if;

                            -- Priority 3: Active module solved -> Advance stage
                            else
                                if state = ST_WIRES and wires_solved = '1' then
                                    solved_reg(0) <= '1';
                                    state         <= ST_BUTTON;
                                    log_we_reg    <= '1';
                                    log_waddr_reg <= log_wptr;
                                    log_din_reg   <= pack_event_word(EVT_STAGE_SOLVED, ST_WIRES, std_logic_vector(strikes_reg), sec_total);
                                    if log_wptr < 63 then
                                        log_wptr <= log_wptr + 1;
                                    end if;

                                elsif state = ST_BUTTON and button_solved = '1' then
                                    solved_reg(1) <= '1';
                                    state         <= ST_SIMON;
                                    log_we_reg    <= '1';
                                    log_waddr_reg <= log_wptr;
                                    log_din_reg   <= pack_event_word(EVT_STAGE_SOLVED, ST_BUTTON, std_logic_vector(strikes_reg), sec_total);
                                    if log_wptr < 63 then
                                        log_wptr <= log_wptr + 1;
                                    end if;

                                elsif state = ST_SIMON and simon_solved = '1' then
                                    solved_reg(2) <= '1';
                                    state         <= ST_MORSE;
                                    log_we_reg    <= '1';
                                    log_waddr_reg <= log_wptr;
                                    log_din_reg   <= pack_event_word(EVT_STAGE_SOLVED, ST_SIMON, std_logic_vector(strikes_reg), sec_total);
                                    if log_wptr < 63 then
                                        log_wptr <= log_wptr + 1;
                                    end if;

                                elsif state = ST_MORSE and morse_solved = '1' then
                                    solved_reg(3) <= '1';
                                    state         <= ST_DEFUSED;
                                    replay_active <= '0';
                                    log_we_reg    <= '1';
                                    log_waddr_reg <= log_wptr;
                                    log_din_reg   <= pack_event_word(EVT_DEFUSED, ST_MORSE, std_logic_vector(strikes_reg), sec_total);
                                    if log_wptr < 63 then
                                        log_wptr <= log_wptr + 1;
                                    end if;
                                end if;
                            end if;
                        end if; -- start_reg = '0'

                    when ST_DEFUSED | ST_DETONATED =>
                        -- BTN1: Step through Black Box BRAM Event Log on board LEDs!
                        if btn_rise(1) = '1' and log_wptr > 0 then
                            log_re_reg <= '1';
                            if replay_active = '0' then
                                replay_active <= '1';
                                replay_addr   <= (others => '0');
                            else
                                if replay_addr + 1 < log_wptr then
                                    replay_addr <= replay_addr + 1;
                                else
                                    replay_addr <= (others => '0');
                                end if;
                            end if;
                        -- BTN2: Return to IDLE for a fresh round
                        elsif btn_rise(2) = '1' then
                            replay_active <= '0';
                            state         <= ST_IDLE;
                        end if;

                    when others =>
                        state <= ST_IDLE;
                end case;
            end if;
        end if;
    end process fsm_proc;

    ----------------------------------------------------------------------------
    -- Stage Enable, Timer Control & BRAM Port Outputs
    ----------------------------------------------------------------------------
    start_round  <= start_reg;
    en_wires     <= '1' when state = ST_WIRES  else '0';
    en_button    <= '1' when state = ST_BUTTON else '0';
    en_simon     <= '1' when state = ST_SIMON  else '0';
    en_morse     <= '1' when state = ST_MORSE  else '0';
    timer_run_en <= '1' when (state = ST_WIRES or state = ST_BUTTON or
                              state = ST_SIMON or state = ST_MORSE) else '0';

    state_code  <= state;
    strikes_out <= std_logic_vector(strikes_reg);
    solved_mask <= solved_reg;

    log_we    <= log_we_reg;
    log_waddr <= std_logic_vector(log_waddr_reg);
    log_din   <= log_din_reg;
    log_re    <= log_re_reg;
    log_raddr <= std_logic_vector(replay_addr);
    log_count <= std_logic_vector(log_wptr);

    ----------------------------------------------------------------------------
    -- Standalone Zybo Z7-10 LED (LD0-3) & RGB LED (LD6) Display Multiplexer
    ----------------------------------------------------------------------------
    visual_proc : process(state, blink_bit, chase_idx, wire_scan_slot, wire_colors,
                          serial_id, sec_ones, sec_total, button_holding, btn_color,
                          simon_led, morse_led, strikes_reg, strike_flash_cnt,
                          btn_level, replay_active, log_dout)
        variable sec_int : integer range 0 to 255;
        variable log_evt : event_code_t;
        variable log_stg : state_code_t;
    begin
        led_out  <= "0000";
        rgb_mode <= RGB_OFF;
        sec_int  := to_integer(unsigned(sec_total));

        case state is
            when ST_IDLE =>
                case chase_idx is
                    when "00"   => led_out <= "0001";
                    when "01"   => led_out <= "0010";
                    when "10"   => led_out <= "0100";
                    when others => led_out <= "1000";
                end case;
                rgb_mode <= RGB_CYAN_PULSE;

            when ST_WIRES =>
                -- 5-slot Wire & Serial Number Scanner on LD0-3 + LD6
                case wire_scan_slot is
                    when 0 =>
                        led_out  <= "0001"; -- Wire 0 (SW0)
                        rgb_mode <= color_to_rgb(wire_colors(1 downto 0));
                    when 1 =>
                        led_out  <= "0010"; -- Wire 1 (SW1)
                        rgb_mode <= color_to_rgb(wire_colors(3 downto 2));
                    when 2 =>
                        led_out  <= "0100"; -- Wire 2 (SW2)
                        rgb_mode <= color_to_rgb(wire_colors(5 downto 4));
                    when 3 =>
                        led_out  <= "1000"; -- Wire 3 (SW3)
                        rgb_mode <= color_to_rgb(wire_colors(7 downto 6));
                    when others =>
                        led_out  <= serial_id; -- 4-bit Binary Serial (LD0 = ODD!)
                        rgb_mode <= RGB_GREEN; -- Green = Serial Number slot
                end case;

            when ST_BUTTON =>
                -- Live 4-bit BCD sec_ones digit on LD0-3 (9..0)
                led_out <= sec_ones;
                if button_holding = '1' then
                    rgb_mode <= color_to_rgb(btn_color);
                else
                    rgb_mode <= RGB_OFF;
                end if;

            when ST_SIMON =>
                led_out  <= simon_led;
                rgb_mode <= strikes_to_rgb(strikes_reg);

            when ST_MORSE =>
                led_out <= morse_led & "111";
                if morse_led = '1' then
                    rgb_mode <= RGB_YELLOW;
                else
                    rgb_mode <= RGB_OFF;
                end if;

            when ST_DEFUSED =>
                if replay_active = '1' then
                    log_evt := log_dout(15 downto 13);
                    log_stg := log_dout(12 downto 10);
                    led_out <= '0' & log_stg;
                    case log_evt is
                        when EVT_GAME_START   => rgb_mode <= RGB_CYAN_PULSE;
                        when EVT_STAGE_SOLVED => rgb_mode <= RGB_GREEN;
                        when EVT_STRIKE       => rgb_mode <= RGB_YELLOW;
                        when EVT_DEFUSED      => rgb_mode <= RGB_WHITE;
                        when others           => rgb_mode <= RGB_RED;
                    end case;
                else
                    led_out  <= "1111";
                    rgb_mode <= RGB_GREEN;
                end if;

            when ST_DETONATED =>
                if replay_active = '1' then
                    log_evt := log_dout(15 downto 13);
                    log_stg := log_dout(12 downto 10);
                    led_out <= '0' & log_stg;
                    case log_evt is
                        when EVT_GAME_START   => rgb_mode <= RGB_CYAN_PULSE;
                        when EVT_STAGE_SOLVED => rgb_mode <= RGB_GREEN;
                        when EVT_STRIKE       => rgb_mode <= RGB_YELLOW;
                        when EVT_DEFUSED      => rgb_mode <= RGB_WHITE;
                        when others           => rgb_mode <= RGB_RED;
                    end case;
                else
                    if blink_bit = '1' then
                        led_out <= "1010";
                    else
                        led_out <= "0101";
                    end if;
                    rgb_mode <= RGB_RED_STROBE;
                end if;

            when others =>
                led_out  <= "0000";
                rgb_mode <= RGB_OFF;
        end case;

        -- Hold BTN2 (Status Peek) during Stages 1, 2, or 4: Time Bar + Strike RGB
        if btn_level(2) = '1' and (state = ST_WIRES or state = ST_BUTTON or state = ST_MORSE) then
            if sec_int > 135 then
                led_out <= "1111";
            elsif sec_int > 90 then
                led_out <= "0111";
            elsif sec_int > 45 then
                led_out <= "0011";
            elsif sec_int > 20 then
                led_out <= "0001";
            else
                led_out <= "000" & blink_bit; -- Urgent low-time blink
            end if;
            rgb_mode <= strikes_to_rgb(strikes_reg);
        end if;

        -- Brief Red Strobe override on any strike during active gameplay
        if strike_flash_cnt > 0 and (state = ST_WIRES or state = ST_BUTTON or
                                     state = ST_SIMON or state = ST_MORSE) then
            rgb_mode <= RGB_RED_STROBE;
        end if;
    end process visual_proc;

end architecture behavioral;
