library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ============================================================================
-- energy_monitor_axi : AXI4-Lite slave yang membungkus energy_limiter_top
-- sehingga prosesor ARM (PS Zynq) bisa membaca status dan mengatur MCB.
--
-- Peta register (offset dari base address, default 0x43C0_0000):
--   0x00 CTRL       RW  bit0 = mcb_override (1 = batas MCB dari PS)
--                       bit1 = soft reset (tulis 1 -> pulsa reset, auto-clear)
--   0x04 MCB_VAL    RW  [15:0] batas MCB dari PS (Watt)
--   0x08 BRAM_ADDR  RW  [4:0]  alamat baca trip log
--   0x0C P_SUPPLIED RO  [15:0] daya tersuplai (Watt)
--   0x10 MCB_ACTIVE RO  [15:0] batas MCB aktif (Watt)
--   0x14 ENERGY_WS  RO  [31:0] akumulasi energi (Watt-detik)
--   0x18 STATUS     RO  [31:16] uptime (s) | [9:4] trip count | [1:0] state
--   0x1C BRAM_DATA  RO  [31:16] peak W | [15:4] timestamp | [3:0] switch
--   0x20 IO         RO  [3:0] sw | [7:4] relay (led) | [10:8] rgb | [15:12] btn
--   0x24 ID         RO  0xE11E_0001
-- ============================================================================
entity energy_monitor_axi is
    Generic (
        CLK_FREQ_HZ        : integer := 100_000_000; -- FCLK_CLK0 dari PS
        C_S_AXI_DATA_WIDTH : integer := 32;
        C_S_AXI_ADDR_WIDTH : integer := 6
    );
    Port (
        -- Pin fisik board
        sw     : in  STD_LOGIC_VECTOR(3 downto 0);
        btn    : in  STD_LOGIC_VECTOR(3 downto 0);
        led    : out STD_LOGIC_VECTOR(3 downto 0);
        led6_r : out STD_LOGIC;
        led6_g : out STD_LOGIC;
        led6_b : out STD_LOGIC;

        -- AXI4-Lite slave
        s_axi_aclk    : in  STD_LOGIC;
        s_axi_aresetn : in  STD_LOGIC;
        s_axi_awaddr  : in  STD_LOGIC_VECTOR(C_S_AXI_ADDR_WIDTH-1 downto 0);
        s_axi_awprot  : in  STD_LOGIC_VECTOR(2 downto 0);
        s_axi_awvalid : in  STD_LOGIC;
        s_axi_awready : out STD_LOGIC;
        s_axi_wdata   : in  STD_LOGIC_VECTOR(C_S_AXI_DATA_WIDTH-1 downto 0);
        s_axi_wstrb   : in  STD_LOGIC_VECTOR((C_S_AXI_DATA_WIDTH/8)-1 downto 0);
        s_axi_wvalid  : in  STD_LOGIC;
        s_axi_wready  : out STD_LOGIC;
        s_axi_bresp   : out STD_LOGIC_VECTOR(1 downto 0);
        s_axi_bvalid  : out STD_LOGIC;
        s_axi_bready  : in  STD_LOGIC;
        s_axi_araddr  : in  STD_LOGIC_VECTOR(C_S_AXI_ADDR_WIDTH-1 downto 0);
        s_axi_arprot  : in  STD_LOGIC_VECTOR(2 downto 0);
        s_axi_arvalid : in  STD_LOGIC;
        s_axi_arready : out STD_LOGIC;
        s_axi_rdata   : out STD_LOGIC_VECTOR(C_S_AXI_DATA_WIDTH-1 downto 0);
        s_axi_rresp   : out STD_LOGIC_VECTOR(1 downto 0);
        s_axi_rvalid  : out STD_LOGIC;
        s_axi_rready  : in  STD_LOGIC
    );
end energy_monitor_axi;

architecture rtl of energy_monitor_axi is
    -- Register yang ditulis PS
    signal reg_ctrl      : STD_LOGIC_VECTOR(31 downto 0) := (others => '0');
    signal reg_mcb_val   : STD_LOGIC_VECTOR(31 downto 0) := (others => '0');
    signal reg_bram_addr : STD_LOGIC_VECTOR(31 downto 0) := (others => '0');
    signal soft_rst      : STD_LOGIC := '0';

    -- Handshake AXI
    signal awready_i : STD_LOGIC := '0';
    signal wready_i  : STD_LOGIC := '0';
    signal bvalid_i  : STD_LOGIC := '0';
    signal arready_i : STD_LOGIC := '0';
    signal rvalid_i  : STD_LOGIC := '0';
    signal rdata_i   : STD_LOGIC_VECTOR(31 downto 0) := (others => '0');

    -- Sinyal dari core
    signal core_btn     : STD_LOGIC_VECTOR(3 downto 0);
    signal core_led     : STD_LOGIC_VECTOR(3 downto 0);
    signal core_r, core_g, core_b : STD_LOGIC;
    signal p_supplied   : STD_LOGIC_VECTOR(15 downto 0);
    signal mcb_active   : STD_LOGIC_VECTOR(15 downto 0);
    signal energy_ws    : STD_LOGIC_VECTOR(31 downto 0);
    signal status_reg   : STD_LOGIC_VECTOR(31 downto 0);
    signal bram_data    : STD_LOGIC_VECTOR(31 downto 0);
begin

    -- ------------------------------------------------------------------
    -- Core energy limiter (sama persis dengan versi standalone)
    -- Reset = BTN0 fisik ATAU soft reset dari PS
    -- ------------------------------------------------------------------
    core_btn <= btn(3 downto 1) & (btn(0) or soft_rst);

    U_CORE : entity work.energy_limiter_top
        generic map (
            CLK_FREQ_HZ => CLK_FREQ_HZ
        )
        port map (
            clk              => s_axi_aclk,
            sw               => sw,
            btn              => core_btn,
            led              => core_led,
            led6_r           => core_r,
            led6_g           => core_g,
            led6_b           => core_b,
            axi_mcb_override => reg_ctrl(0),
            axi_mcb_val      => reg_mcb_val(15 downto 0),
            axi_bram_addr    => reg_bram_addr(4 downto 0),
            axi_p_supplied   => p_supplied,
            axi_mcb_active   => mcb_active,
            axi_energy_ws    => energy_ws,
            axi_status_reg   => status_reg,
            axi_bram_data    => bram_data
        );

    led    <= core_led;
    led6_r <= core_r;
    led6_g <= core_g;
    led6_b <= core_b;

    -- ------------------------------------------------------------------
    -- AXI4-Lite write channel
    -- ------------------------------------------------------------------
    s_axi_awready <= awready_i;
    s_axi_wready  <= wready_i;
    s_axi_bvalid  <= bvalid_i;
    s_axi_bresp   <= "00";

    process(s_axi_aclk)
        variable idx : integer range 0 to 15;
    begin
        if rising_edge(s_axi_aclk) then
            if s_axi_aresetn = '0' then
                awready_i     <= '0';
                wready_i      <= '0';
                bvalid_i      <= '0';
                reg_ctrl      <= (others => '0');
                reg_mcb_val   <= (others => '0');
                reg_bram_addr <= (others => '0');
                soft_rst      <= '0';
            else
                soft_rst <= '0';

                -- Terima alamat & data bersamaan (satu transaksi per waktu)
                if awready_i = '0' and wready_i = '0' and bvalid_i = '0'
                   and s_axi_awvalid = '1' and s_axi_wvalid = '1' then
                    awready_i <= '1';
                    wready_i  <= '1';
                    idx := to_integer(unsigned(s_axi_awaddr(5 downto 2)));
                    case idx is
                        when 0 =>
                            -- bit1 = soft reset (pulsa), tidak disimpan
                            reg_ctrl    <= (others => '0');
                            reg_ctrl(0) <= s_axi_wdata(0);
                            soft_rst <= s_axi_wdata(1);
                        when 1 => reg_mcb_val   <= s_axi_wdata;
                        when 2 => reg_bram_addr <= s_axi_wdata;
                        when others => null; -- register read-only
                    end case;
                else
                    awready_i <= '0';
                    wready_i  <= '0';
                end if;

                if awready_i = '1' and wready_i = '1' then
                    bvalid_i <= '1';
                elsif bvalid_i = '1' and s_axi_bready = '1' then
                    bvalid_i <= '0';
                end if;
            end if;
        end if;
    end process;

    -- ------------------------------------------------------------------
    -- AXI4-Lite read channel
    -- ------------------------------------------------------------------
    s_axi_arready <= arready_i;
    s_axi_rvalid  <= rvalid_i;
    s_axi_rresp   <= "00";
    s_axi_rdata   <= rdata_i;

    process(s_axi_aclk)
        variable idx : integer range 0 to 15;
    begin
        if rising_edge(s_axi_aclk) then
            if s_axi_aresetn = '0' then
                arready_i <= '0';
                rvalid_i  <= '0';
                rdata_i   <= (others => '0');
            else
                if arready_i = '0' and rvalid_i = '0' and s_axi_arvalid = '1' then
                    arready_i <= '1';
                    rvalid_i  <= '1';
                    idx := to_integer(unsigned(s_axi_araddr(5 downto 2)));
                    case idx is
                        when 0  => rdata_i <= reg_ctrl;
                        when 1  => rdata_i <= reg_mcb_val;
                        when 2  => rdata_i <= reg_bram_addr;
                        when 3  => rdata_i <= x"0000" & p_supplied;
                        when 4  => rdata_i <= x"0000" & mcb_active;
                        when 5  => rdata_i <= energy_ws;
                        when 6  => rdata_i <= status_reg;
                        when 7  => rdata_i <= bram_data;
                        when 8  => rdata_i <= x"0000" & btn & '0' & core_r & core_g & core_b
                                              & core_led & sw;
                        when 9  => rdata_i <= x"E11E0001";
                        when others => rdata_i <= (others => '0');
                    end case;
                else
                    arready_i <= '0';
                    if rvalid_i = '1' and s_axi_rready = '1' then
                        rvalid_i <= '0';
                    end if;
                end if;
            end if;
        end if;
    end process;

end rtl;
