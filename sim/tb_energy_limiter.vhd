library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_energy_limiter is
end tb_energy_limiter;

architecture Behavioral of tb_energy_limiter is
    constant CLK_PERIOD : time := 8 ns; -- 125 MHz

    signal clk            : STD_LOGIC := '0';
    signal sw             : STD_LOGIC_VECTOR(3 downto 0) := "0000";
    signal btn            : STD_LOGIC_VECTOR(3 downto 0) := "0000";
    signal led            : STD_LOGIC_VECTOR(3 downto 0);
    signal led6_r, led6_g, led6_b : STD_LOGIC;
    signal axi_p_supplied : STD_LOGIC_VECTOR(15 downto 0);
    signal axi_mcb_active : STD_LOGIC_VECTOR(15 downto 0);
    signal axi_energy_ws  : STD_LOGIC_VECTOR(31 downto 0);
    signal axi_status_reg : STD_LOGIC_VECTOR(31 downto 0);
    signal axi_bram_data  : STD_LOGIC_VECTOR(31 downto 0);
begin

    -- Unit Under Test (UUT) dengan skala 20 siklus/detik agar simulasi cepat
    UUT : entity work.energy_limiter_top
        generic map (
            CLK_FREQ_HZ => 20
        )
        port map (
            clk            => clk,
            sw             => sw,
            btn            => btn,
            led            => led,
            led6_r         => led6_r,
            led6_g         => led6_g,
            led6_b         => led6_b,
            axi_p_supplied => axi_p_supplied,
            axi_mcb_active => axi_mcb_active,
            axi_energy_ws  => axi_energy_ws,
            axi_status_reg => axi_status_reg,
            axi_bram_data  => axi_bram_data
        );

    -- Generator Clock 125 MHz
    clk_process : process
    begin
        clk <= '0';
        wait for CLK_PERIOD / 2;
        clk <= '1';
        wait for CLK_PERIOD / 2;
    end process;

    -- Stimulus Pengujian Skenario
    stim_proc : process
    begin
        -- 1. Reset Awal Sistem (MCB default = 900 W)
        btn(0) <= '1';
        wait for 40 ns;
        btn(0) <= '0';
        wait for 80 ns;

        -- 2. Kondisi Aman: Nyalakan SW0 (100W) + SW1 (300W) = 400W (< 720W) -> RGB Hijau
        sw <= "0011";
        wait for 320 ns; -- 2 detik simulasi

        -- 3. Kondisi Peringatan: Tambah SW2 (450W) -> Total 850W (80%-100% MCB) -> RGB Kuning
        sw <= "0111";
        wait for 320 ns;

        -- 4. Kondisi Overload > 3 detik: Tambah SW3 (900W) -> Total 1750W (> 900W)
        -- Masuk GRACE_PERIOD selama 3 detik (480 ns), lalu masuk AUTO_SHEDDING (SW3 diputus)
        sw <= "1111";
        wait for 800 ns; -- ~5 detik simulasi -> LED3 harus mati, tersisa 850W

        -- 5. Tekan tombol Reset (BTN0) setelah SW3 dimatikan manual
        sw <= "0111";
        btn(0) <= '1';
        wait for 40 ns;
        btn(0) <= '0';
        wait for 320 ns;

        -- 6. Naikkan kapasitas MCB ke 1300W menggunakan BTN1, lalu nyalakan SW3 + SW1 = 1200W
        btn(1) <= '1';
        wait for 24 ns;
        btn(1) <= '0';
        sw <= "1010"; -- 900W + 300W = 1200W (Warning pada batas 1300W)
        wait for 400 ns;

        wait;
    end process;

end Behavioral;
