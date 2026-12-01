library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity power_protection_fsm is
    Generic (
        CLK_FREQ_HZ : integer := 125_000_000 -- 125 MHz untuk Zybo Z7-10 (ubah ke 20 saat testbench)
    );
    Port (
        clk           : in  STD_LOGIC;
        rst           : in  STD_LOGIC;
        sw_in         : in  STD_LOGIC_VECTOR(3 downto 0);
        p_total_raw   : in  UNSIGNED(15 downto 0);
        mcb_limit     : in  UNSIGNED(15 downto 0);
        warn_flag     : in  STD_LOGIC;
        overload_flag : in  STD_LOGIC;
        relay_out     : out STD_LOGIC_VECTOR(3 downto 0); -- Mengendalikan LED0-LED3
        rgb_led       : out STD_LOGIC_VECTOR(2 downto 0); -- (2)=R, (1)=G, (0)=B
        p_supplied    : out UNSIGNED(15 downto 0);
        energy_ws     : out UNSIGNED(31 downto 0);        -- Akumulasi energi (Watt-detik)
        uptime_sec    : out UNSIGNED(15 downto 0);
        state_code    : out STD_LOGIC_VECTOR(1 downto 0);
        trip_pulse    : out STD_LOGIC                     -- Pulsa 1 siklus saat masuk AUTO_SHEDDING
    );
end power_protection_fsm;

architecture Behavioral of power_protection_fsm is
    type state_type is (IDLE_NORMAL, WARNING_STATE, GRACE_PERIOD, AUTO_SHEDDING);
    signal current_state, next_state : state_type;

    signal clk_cnt      : integer range 0 to CLK_FREQ_HZ := 0;
    signal tick_1hz     : STD_LOGIC := '0';
    signal blink_2hz    : STD_LOGIC := '0';
    signal grace_cnt    : integer range 0 to 3 := 3;

    signal shed_mask    : STD_LOGIC_VECTOR(3 downto 0) := "1111";
    signal effective_sw : STD_LOGIC_VECTOR(3 downto 0);
    signal calc_p_supp  : UNSIGNED(15 downto 0);
    signal acc_energy   : UNSIGNED(31 downto 0) := (others => '0');
    signal sec_counter  : UNSIGNED(15 downto 0) := (others => '0');
begin

    -- 1. Clock Divider untuk menghasilkan detak 1 Hz dan kedipan 2 Hz
    process(clk, rst)
    begin
        if rst = '1' then
            clk_cnt   <= 0;
            tick_1hz  <= '0';
            blink_2hz <= '0';
        elsif rising_edge(clk) then
            if clk_cnt = CLK_FREQ_HZ - 1 then
                clk_cnt  <= 0;
                tick_1hz <= '1';
            else
                clk_cnt  <= clk_cnt + 1;
                tick_1hz <= '0';
            end if;

            if clk_cnt = (CLK_FREQ_HZ / 2) - 1 or clk_cnt = CLK_FREQ_HZ - 1 then
                blink_2hz <= not blink_2hz;
            end if;
        end if;
    end process;

    -- 2. Register State, Counter Grace Period, & Logika Auto-Shedding
    process(clk, rst)
    begin
        if rst = '1' then
            current_state <= IDLE_NORMAL;
            grace_cnt     <= 3;
            shed_mask     <= "1111";
            trip_pulse    <= '0';
        elsif rising_edge(clk) then
            current_state <= next_state;
            trip_pulse    <= '0';

            case current_state is
                when IDLE_NORMAL | WARNING_STATE =>
                    grace_cnt <= 3;
                    shed_mask <= "1111";

                when GRACE_PERIOD =>
                    if overload_flag = '0' then
                        grace_cnt <= 3;
                    elsif tick_1hz = '1' then
                        if grace_cnt > 1 then
                            grace_cnt <= grace_cnt - 1;
                        else
                            -- Masa tenggang habis -> lakukan pemutusan otomatis (Auto-Shedding)
                            trip_pulse <= '1';
                            if sw_in(3) = '1' and (p_total_raw - to_unsigned(900, 16) > mcb_limit) then
                                shed_mask <= "0011"; -- Putus SW3 (900W) dan SW2 (450W)
                            elsif sw_in(3) = '1' then
                                shed_mask <= "0111"; -- Putus SW3 (900W)
                            elsif sw_in(2) = '1' then
                                shed_mask <= "1011"; -- Putus SW2 (450W)
                            else
                                shed_mask <= "1101"; -- Putus SW1 (300W)
                            end if;
                        end if;
                    end if;

                when AUTO_SHEDDING =>
                    -- Tetap menahan pemutusan beban sampai tombol Reset ditekan
                    null;
            end case;
        end if;
    end process;

    -- 3. Combinational Next-State Logic
    process(current_state, warn_flag, overload_flag, tick_1hz, grace_cnt)
    begin
        next_state <= current_state;
        case current_state is
            when IDLE_NORMAL =>
                if overload_flag = '1' then
                    next_state <= GRACE_PERIOD;
                elsif warn_flag = '1' then
                    next_state <= WARNING_STATE;
                end if;

            when WARNING_STATE =>
                if overload_flag = '1' then
                    next_state <= GRACE_PERIOD;
                elsif warn_flag = '0' then
                    next_state <= IDLE_NORMAL;
                end if;

            when GRACE_PERIOD =>
                if overload_flag = '0' then
                    if warn_flag = '1' then
                        next_state <= WARNING_STATE;
                    else
                        next_state <= IDLE_NORMAL;
                    end if;
                elsif tick_1hz = '1' and grace_cnt = 1 then
                    next_state <= AUTO_SHEDDING;
                end if;

            when AUTO_SHEDDING =>
                -- Hanya keluar jika rst = '1'
                next_state <= AUTO_SHEDDING;
        end case;
    end process;

    -- 4. Perhitungan Daya Aktual Tersuplai & Akumulator Energi (Ws)
    effective_sw <= sw_in and shed_mask;
    relay_out    <= effective_sw;

    process(effective_sw)
        variable p_tmp : UNSIGNED(15 downto 0);
    begin
        p_tmp := (others => '0');
        if effective_sw(0) = '1' then p_tmp := p_tmp + 100; end if;
        if effective_sw(1) = '1' then p_tmp := p_tmp + 300; end if;
        if effective_sw(2) = '1' then p_tmp := p_tmp + 450; end if;
        if effective_sw(3) = '1' then p_tmp := p_tmp + 900; end if;
        calc_p_supp <= p_tmp;
    end process;

    p_supplied <= calc_p_supp;

    process(clk, rst)
    begin
        if rst = '1' then
            acc_energy  <= (others => '0');
            sec_counter <= (others => '0');
        elsif rising_edge(clk) then
            if tick_1hz = '1' then
                acc_energy  <= acc_energy + resize(calc_p_supp, 32);
                sec_counter <= sec_counter + 1;
            end if;
        end if;
    end process;

    energy_ws  <= acc_energy;
    uptime_sec <= sec_counter;

    -- 5. Output Indikator RGB LED & Kode State
    with current_state select
        rgb_led <= "010"               when IDLE_NORMAL,   -- Hijau
                   "110"               when WARNING_STATE, -- Kuning (Merah + Hijau)
                   blink_2hz & "00"    when GRACE_PERIOD,  -- Merah Berkedip Cepat
                   "100"               when AUTO_SHEDDING; -- Merah Solid

    with current_state select
        state_code <= "00" when IDLE_NORMAL,
                      "01" when WARNING_STATE,
                      "10" when GRACE_PERIOD,
                      "11" when AUTO_SHEDDING;

end Behavioral;
