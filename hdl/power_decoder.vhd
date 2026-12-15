library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity power_decoder is
    Port (
        sw            : in  STD_LOGIC_VECTOR(3 downto 0);
        mcb_sel       : in  STD_LOGIC_VECTOR(1 downto 0); -- "00":900W, "01":1300W, "10":2200W
        mcb_override  : in  STD_LOGIC;                    -- '1' jika batas diatur dari PS (UART)
        mcb_ps_val    : in  UNSIGNED(15 downto 0);
        p_total       : out UNSIGNED(15 downto 0);
        mcb_limit_out : out UNSIGNED(15 downto 0);
        warn_flag     : out STD_LOGIC;
        overload_flag : out STD_LOGIC
    );
end power_decoder;

architecture Dataflow of power_decoder is
    signal watt_0, watt_1, watt_2, watt_3 : UNSIGNED(15 downto 0);
    signal sum_watt      : UNSIGNED(15 downto 0);
    signal mcb_hw_limit  : UNSIGNED(15 downto 0);
    signal active_limit  : UNSIGNED(15 downto 0);
    signal warn_thresh   : UNSIGNED(15 downto 0);
begin
    -- Dekoder daya tiap perangkat menggunakan Dataflow (when-else)
    watt_0 <= to_unsigned(100, 16) when sw(0) = '1' else to_unsigned(0, 16); -- Lampu & Kipas
    watt_1 <= to_unsigned(300, 16) when sw(1) = '1' else to_unsigned(0, 16); -- Laptop / PC
    watt_2 <= to_unsigned(450, 16) when sw(2) = '1' else to_unsigned(0, 16); -- Rice Cooker
    watt_3 <= to_unsigned(900, 16) when sw(3) = '1' else to_unsigned(0, 16); -- Water Heater

    -- Adder kombinasional paralel
    sum_watt <= watt_0 + watt_1 + watt_2 + watt_3;
    p_total  <= sum_watt;

    -- Seleksi kapasitas MCB hardware menggunakan Dataflow (with-select)
    with mcb_sel select
        mcb_hw_limit <= to_unsigned(900, 16)  when "00",
                        to_unsigned(1300, 16) when "01",
                        to_unsigned(2200, 16) when "10",
                        to_unsigned(900, 16)  when others;

    -- Pilihan batas MCB dari tombol board atau dari prosesor ARM (PS)
    active_limit  <= mcb_ps_val when mcb_override = '1' else mcb_hw_limit;
    mcb_limit_out <= active_limit;

    -- Ambang peringatan ~81.25% (13/16 kapasitas MCB menggunakan shift bit agar hemat LUT)
    warn_thresh <= shift_right(active_limit, 1) + shift_right(active_limit, 2) + shift_right(active_limit, 4);

    -- Komparator status beban
    warn_flag     <= '1' when (sum_watt >= warn_thresh and sum_watt <= active_limit) else '0';
    overload_flag <= '1' when (sum_watt > active_limit) else '0';

end Dataflow;
