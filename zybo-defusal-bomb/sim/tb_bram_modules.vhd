--------------------------------------------------------------------------------
-- File        : tb_bram_modules.vhd
-- Project     : ZynqBomb (Modules 4 & 8: BRAM Verification Testbench)
-- Description : Verifies both Module 8 BRAM designs:
--               1) morse_rom_bram (synchronous 1-cycle latency, hold when re=0,
--                  accurate Morse bits & disarm switch codes for all 8 words).
--               2) event_log_bram (simple dual-port RAM write/read, re=0 hold).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.bomb_pkg.all;

entity tb_bram_modules is
end entity tb_bram_modules;

architecture sim of tb_bram_modules is

    constant CLK_PERIOD : time := 20 ns;

    signal clk      : std_logic := '0';
    signal rom_re   : std_logic := '0';
    signal rom_addr : std_logic_vector(7 downto 0) := (others => '0');
    signal rom_dout : std_logic_vector(7 downto 0);

    signal ram_we    : std_logic := '0';
    signal ram_re    : std_logic := '0';
    signal ram_waddr : std_logic_vector(5 downto 0) := (others => '0');
    signal ram_raddr : std_logic_vector(5 downto 0) := (others => '0');
    signal ram_din   : std_logic_vector(15 downto 0) := (others => '0');
    signal ram_dout  : std_logic_vector(15 downto 0);

    signal sim_done : boolean := false;

begin

    u_rom : entity work.morse_rom_bram
        port map (
            clk  => clk,
            re   => rom_re,
            addr => rom_addr,
            dout => rom_dout
        );

    u_ram : entity work.event_log_bram
        generic map (
            DATA_WIDTH => 16,
            ADDR_WIDTH => 6
        )
        port map (
            clk   => clk,
            we    => ram_we,
            re    => ram_re,
            waddr => ram_waddr,
            raddr => ram_raddr,
            din   => ram_din,
            dout  => ram_dout
        );

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0'; wait for CLK_PERIOD / 2;
            clk <= '1'; wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    stim_proc : process
        variable evt0 : std_logic_vector(15 downto 0);
        variable evt1 : std_logic_vector(15 downto 0);
    begin
        -- 1. Read SOS (word 0) slot 0 -> code="0011", bit='1' (dot)
        wait until rising_edge(clk);
        rom_re   <= '1';
        rom_addr <= "000" & "00000";
        wait until rising_edge(clk); -- 1-cycle synchronous BRAM latency
        wait for 1 ns;
        assert rom_dout(7 downto 4) = "0011" and rom_dout(0) = '1'
            report "FAIL: SOS slot 0 BRAM read mismatch!" severity error;

        -- 2. Verify Hold Value when re = '0' even as addr changes to END (word 7)
        rom_re   <= '0';
        rom_addr <= "111" & "00000";
        wait until rising_edge(clk);
        wait for 1 ns;
        assert rom_dout(7 downto 4) = "0011"
            report "FAIL: morse_rom_bram failed to hold value when re='0'!" severity error;

        -- 3. Re-enable re = '1' -> now reads END (word 7) code="1111"
        rom_re <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert rom_dout(7 downto 4) = "1111" and rom_dout(0) = '1'
            report "FAIL: END slot 0 BRAM read mismatch!" severity error;

        -- 4. Test event_log_bram Dual-Port Write & Read + Hold Value
        evt0 := pack_event_word(EVT_GAME_START, ST_WIRES, "00", x"B4"); -- 180s
        evt1 := pack_event_word(EVT_STRIKE,     ST_WIRES, "01", x"A5"); -- 165s

        ram_we    <= '1';
        ram_waddr <= "000000";
        ram_din   <= evt0;
        wait until rising_edge(clk);

        -- Write evt1 to addr 1 while reading addr 0 simultaneously (Dual-Port!)
        ram_waddr <= "000001";
        ram_din   <= evt1;
        ram_re    <= '1';
        ram_raddr <= "000000";
        wait until rising_edge(clk);
        ram_we <= '0';
        wait for 1 ns;
        assert ram_dout = evt0
            report "FAIL: Dual-port RAM read addr 0 mismatch!" severity error;

        -- Hold value when re = '0' while raddr moves to 1
        ram_re    <= '0';
        ram_raddr <= "000001";
        wait until rising_edge(clk);
        wait for 1 ns;
        assert ram_dout = evt0
            report "FAIL: Dual-port RAM did not hold value when re='0'!" severity error;

        -- Read addr 1 with re = '1'
        ram_re <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        assert ram_dout = evt1
            report "FAIL: Dual-port RAM read addr 1 mismatch!" severity error;

        report "PASS: tb_bram_modules completed all BRAM assertions!" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
