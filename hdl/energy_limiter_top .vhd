library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity energy_limiter_top is
    Generic (
        CLK_FREQ_HZ : integer := 125_000_000
    );
    Port (
        clk              : in  STD_LOGIC;
        sw               : in  STD_LOGIC_VECTOR(3 downto 0);
        btn              : in  STD_LOGIC_VECTOR(3 downto 0); -- btn(0)=Reset, btn(1)=Ubah MCB
        led              : out STD_LOGIC_VECTOR(3 downto 0);
        led6_r           : out STD_LOGIC;
        led6_g           : out STD_LOGIC;
        led6_b           : out STD_LOGIC;
        -- Antarmuka untuk Custom AXI IP / PS (opsional saat standalone)
        axi_mcb_override : in  STD_LOGIC := '0';
        axi_mcb_val      : in  STD_LOGIC_VECTOR(15 downto 0) := (others => '0');
        axi_bram_addr    : in  STD_LOGIC_VECTOR(4 downto 0)  := (others => '0');
        axi_p_supplied   : out STD_LOGIC_VECTOR(15 downto 0);
        axi_mcb_active   : out STD_LOGIC_VECTOR(15 downto 0);
        axi_energy_ws    : out STD_LOGIC_VECTOR(31 downto 0);
        axi_status_reg   : out STD_LOGIC_VECTOR(31 downto 0);
        axi_bram_data    : out STD_LOGIC_VECTOR(31 downto 0)
    );
end energy_limiter_top;

architecture Structural of energy_limiter_top is
    signal mcb_sel_reg    : UNSIGNED(1 downto 0) := "00";
    signal btn1_prev      : STD_LOGIC := '0';

    signal s_p_raw        : UNSIGNED(15 downto 0);
    signal s_mcb_limit    : UNSIGNED(15 downto 0);
    signal s_warn         : STD_LOGIC;
    signal s_overload     : STD_LOGIC;
    signal s_rgb          : STD_LOGIC_VECTOR(2 downto 0);
    signal s_p_supp       : UNSIGNED(15 downto 0);
    signal s_energy_ws    : UNSIGNED(31 downto 0);
    signal s_uptime       : UNSIGNED(15 downto 0);
    signal s_state_code   : STD_LOGIC_VECTOR(1 downto 0);
    signal s_trip_pulse   : STD_LOGIC;
    signal s_trip_count   : UNSIGNED(5 downto 0);
begin

    -- Edge detector tombol BTN1 untuk siklus kapasitas MCB (900 -> 1300 -> 2200 VA)
    process(clk)
    begin
        if rising_edge(clk) then
            if btn(0) = '1' then
                mcb_sel_reg <= "00";
            elsif btn(1) = '1' and btn1_prev = '0' then
                if mcb_sel_reg = "10" then
                    mcb_sel_reg <= "00";
                else
                    mcb_sel_reg <= mcb_sel_reg + 1;
                end if;
            end if;
            btn1_prev <= btn(1);
        end if;
    end process;

    -- Instansiasi Modul Dataflow
    U_DECODER : entity work.power_decoder
        port map (
            sw            => sw,
            mcb_sel       => std_logic_vector(mcb_sel_reg),
            mcb_override  => axi_mcb_override,
            mcb_ps_val    => unsigned(axi_mcb_val),
            p_total       => s_p_raw,
            mcb_limit_out => s_mcb_limit,
            warn_flag     => s_warn,
            overload_flag => s_overload
        );

    -- Instansiasi Modul FSM & Akumulator Energi
    U_FSM : entity work.power_protection_fsm
        generic map (
            CLK_FREQ_HZ => CLK_FREQ_HZ
        )
        port map (
            clk           => clk,
            rst           => btn(0),
            sw_in         => sw,
            p_total_raw   => s_p_raw,
            mcb_limit     => s_mcb_limit,
            warn_flag     => s_warn,
            overload_flag => s_overload,
            relay_out     => led,
            rgb_led       => s_rgb,
            p_supplied    => s_p_supp,
            energy_ws     => s_energy_ws,
            uptime_sec    => s_uptime,
            state_code    => s_state_code,
            trip_pulse    => s_trip_pulse
        );

    -- Instansiasi Modul BRAM Logger
    U_LOGGER : entity work.trip_logger_bram
        port map (
            clk        => clk,
            rst        => btn(0),
            we         => s_trip_pulse,
            peak_watt  => s_p_raw,
            timestamp  => s_uptime,
            sw_status  => sw,
            rd_addr    => axi_bram_addr,
            rd_data    => axi_bram_data,
            trip_count => s_trip_count
        );

    -- Mapping Output ke Pin Fisik & Register AXI
    led6_r <= s_rgb(2);
    led6_g <= s_rgb(1);
    led6_b <= s_rgb(0);

    axi_p_supplied <= std_logic_vector(s_p_supp);
    axi_mcb_active <= std_logic_vector(s_mcb_limit);
    axi_energy_ws  <= std_logic_vector(s_energy_ws);
    axi_status_reg <= std_logic_vector(s_uptime) & "000000" &
                      std_logic_vector(s_trip_count) & "00" & s_state_code;

end Structural;
