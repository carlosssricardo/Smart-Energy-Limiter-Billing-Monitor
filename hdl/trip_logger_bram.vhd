library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity trip_logger_bram is
    Port (
        clk        : in  STD_LOGIC;
        rst        : in  STD_LOGIC;
        we         : in  STD_LOGIC; -- Terhubung ke trip_pulse dari FSM
        peak_watt  : in  UNSIGNED(15 downto 0);
        timestamp  : in  UNSIGNED(15 downto 0);
        sw_status  : in  STD_LOGIC_VECTOR(3 downto 0);
        rd_addr    : in  STD_LOGIC_VECTOR(4 downto 0);
        rd_data    : out STD_LOGIC_VECTOR(31 downto 0);
        trip_count : out UNSIGNED(5 downto 0)
    );
end trip_logger_bram;

architecture Behavioral of trip_logger_bram is
    type ram_type is array (0 to 31) of STD_LOGIC_VECTOR(31 downto 0);
    signal bram_mem  : ram_type := (others => (others => '0'));
    signal wr_ptr    : UNSIGNED(4 downto 0) := (others => '0');
    signal count_reg : UNSIGNED(5 downto 0) := (others => '0');
begin

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                wr_ptr    <= (others => '0');
                count_reg <= (others => '0');
            elsif we = '1' then
                -- Format 32-bit: [31:16] Daya Puncak | [15:4] Timestamp | [3:0] Posisi Switch
                bram_mem(to_integer(wr_ptr)) <= std_logic_vector(peak_watt) &
                                                std_logic_vector(timestamp(11 downto 0)) &
                                                sw_status;
                wr_ptr <= wr_ptr + 1;
                if count_reg < 32 then
                    count_reg <= count_reg + 1;
                end if;
            end if;

            -- Pembacaan sinkron untuk BRAM inference di Vivado
            rd_data <= bram_mem(to_integer(unsigned(rd_addr)));
        end if;
    end process;

    trip_count <= count_reg;

end Behavioral;
