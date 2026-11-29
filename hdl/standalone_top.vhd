library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity standalone_top is
    Port (
        clk    : in  STD_LOGIC;
        sw     : in  STD_LOGIC_VECTOR(3 downto 0);
        btn    : in  STD_LOGIC_VECTOR(3 downto 0);
        led    : out STD_LOGIC_VECTOR(3 downto 0);
        led6_r : out STD_LOGIC;
        led6_g : out STD_LOGIC;
        led6_b : out STD_LOGIC
    );
end standalone_top;

architecture Structural of standalone_top is
begin

    U_CORE : entity work.energy_limiter_top
        generic map (
            CLK_FREQ_HZ => 125_000_000 -- Clock kristal onboard Zybo Z7-10 (Pin K17)
        )
        port map (
            clk              => clk,
            sw               => sw,
            btn              => btn,
            led              => led,
            led6_r           => led6_r,
            led6_g           => led6_g,
            led6_b           => led6_b,
            -- Nonaktifkan antarmuka AXI saat mode standalone
            axi_mcb_override => '0',
            axi_mcb_val      => (others => '0'),
            axi_bram_addr    => (others => '0'),
            axi_p_supplied   => open,
            axi_mcb_active   => open,
            axi_energy_ws    => open,
            axi_status_reg   => open,
            axi_bram_data    => open
        );

end Structural;