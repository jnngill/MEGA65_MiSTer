-- MEGA65 MiSTer port: replacement for the generated termmem.vhdl (no init)
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use ieee.numeric_std.all;
entity termmem is
  port (Clk : in std_logic;
        address : in integer range 0 to 4095;
        we : in std_logic;
        data_i : in unsigned(7 downto 0);
        data_o : out unsigned(7 downto 0);
        writes : out unsigned(7 downto 0);
        no_writes : out unsigned(7 downto 0));
end termmem;
architecture rtl of termmem is
  type ram_t is array (0 to 4095) of unsigned(7 downto 0);
  signal ram : ram_t;
begin
  writes <= x"00"; no_writes <= x"00";
  data_o <= ram(address);
  process(Clk) begin
    if rising_edge(Clk) then
      if we /= '0' then ram(address) <= data_i; end if;
    end if;
  end process;
end rtl;
