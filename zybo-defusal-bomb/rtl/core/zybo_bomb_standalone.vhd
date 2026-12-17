--------------------------------------------------------------------------------
-- File        : zybo_bomb_standalone.vhd
-- Project     : ZynqBomb - Zybo Z7-10 Multi-Module Defusal Bomb (100% Pure VHDL)
-- Course      : Digital System Design (Modules 5 & 6: Direct-to-Zybo Top Level)
-- Standard    : VHDL-93
-- Description : Pure-VHDL top-level wrapper connecting directly to Zybo Z7-10
--               pins (constraints/zybo_bomb.xdc with create_clock uncommented).
--               Use this entity for pure-RTL synthesis without Block Design,
--               OR use vivado/build_bd.tcl for the Module 7 Block Design flow.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity zybo_bomb_standalone is
    generic (
        CLK_FREQ_HZ    : integer := 125000000;
        INIT_SEC_TOTAL : integer := 180;
        SIM_FAST_MODE  : boolean := false
    );
    port (
        sys_clk : in  std_logic;
        sw      : in  std_logic_vector(3 downto 0);
        btn     : in  std_logic_vector(3 downto 0);
        led     : out std_logic_vector(3 downto 0);
        led6_r  : out std_logic;
        led6_g  : out std_logic;
        led6_b  : out std_logic
    );
end entity zybo_bomb_standalone;

architecture structural of zybo_bomb_standalone is

    component tick_gen is
        generic (
            CLK_FREQ_HZ : integer := 125000000;
            TICK_HZ     : integer := 100
        );
        port (
            clk      : in  std_logic;
            rst      : in  std_logic;
            tick_out : out std_logic
        );
    end component;

    component input_conditioner is
        generic (
            DEBOUNCE_TICKS : integer := 2;
            HOLD_RST_TICKS : integer := 200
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
    end component;

    component bomb_top is
        generic (
            INIT_SEC_TOTAL : integer := 180;
            SIM_FAST_MODE  : boolean := false
        );
        port (
            clk           : in  std_logic;
            rst           : in  std_logic;
            tick_100hz    : in  std_logic;
            btn_level     : in  std_logic_vector(3 downto 0);
            btn_rise      : in  std_logic_vector(3 downto 0);
            btn_fall      : in  std_logic_vector(3 downto 0);
            sw_level      : in  std_logic_vector(3 downto 0);
            sw_change     : in  std_logic_vector(3 downto 0);
            led           : out std_logic_vector(3 downto 0);
            led6_r        : out std_logic;
            led6_g        : out std_logic;
            led6_b        : out std_logic;
            dbg_state     : out std_logic_vector(2 downto 0);
            dbg_strikes   : out std_logic_vector(1 downto 0);
            dbg_solved    : out std_logic_vector(3 downto 0);
            dbg_sec_ones  : out std_logic_vector(3 downto 0);
            dbg_seed      : out std_logic_vector(15 downto 0);
            dbg_log_count : out std_logic_vector(5 downto 0);
            dbg_log_dout  : out std_logic_vector(15 downto 0)
        );
    end component;

    for all : tick_gen          use entity work.tick_gen;
    for all : input_conditioner use entity work.input_conditioner;
    for all : bomb_top          use entity work.bomb_top;

    -- Brief power-on reset pulse (16 clocks) so all FFs initialize cleanly
    signal por_cnt   : integer range 0 to 15 := 0;
    signal por_rst   : std_logic := '1';

    signal tick_100hz : std_logic;
    signal btn_level  : std_logic_vector(3 downto 0);
    signal btn_rise   : std_logic_vector(3 downto 0);
    signal btn_fall   : std_logic_vector(3 downto 0);
    signal sw_level   : std_logic_vector(3 downto 0);
    signal sw_change  : std_logic_vector(3 downto 0);
    signal hold_rst   : std_logic;
    signal bomb_rst   : std_logic;

begin

    -- Synchronous power-on reset generator
    por_proc : process(sys_clk)
    begin
        if rising_edge(sys_clk) then
            if por_cnt < 15 then
                por_cnt <= por_cnt + 1;
                por_rst <= '1';
            else
                por_rst <= '0';
            end if;
        end if;
    end process por_proc;

    bomb_rst <= por_rst or hold_rst;

    u_tick : tick_gen
        generic map (
            CLK_FREQ_HZ => CLK_FREQ_HZ,
            TICK_HZ     => 100
        )
        port map (
            clk      => sys_clk,
            rst      => por_rst,
            tick_out => tick_100hz
        );

    u_cond : input_conditioner
        generic map (
            DEBOUNCE_TICKS => 2,
            HOLD_RST_TICKS => 200
        )
        port map (
            clk        => sys_clk,
            rst        => por_rst,
            tick_100hz => tick_100hz,
            btn_raw    => btn,
            sw_raw     => sw,
            btn_level  => btn_level,
            btn_rise   => btn_rise,
            btn_fall   => btn_fall,
            sw_level   => sw_level,
            sw_change  => sw_change,
            hold_rst   => hold_rst
        );

    u_bomb : bomb_top
        generic map (
            INIT_SEC_TOTAL => INIT_SEC_TOTAL,
            SIM_FAST_MODE  => SIM_FAST_MODE
        )
        port map (
            clk           => sys_clk,
            rst           => bomb_rst,
            tick_100hz    => tick_100hz,
            btn_level     => btn_level,
            btn_rise      => btn_rise,
            btn_fall      => btn_fall,
            sw_level      => sw_level,
            sw_change     => sw_change,
            led           => led,
            led6_r        => led6_r,
            led6_g        => led6_g,
            led6_b        => led6_b,
            dbg_state     => open,
            dbg_strikes   => open,
            dbg_solved    => open,
            dbg_sec_ones  => open,
            dbg_seed      => open,
            dbg_log_count => open,
            dbg_log_dout  => open
        );

end architecture structural;
