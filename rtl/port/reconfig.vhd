-- MEGA65 MiSTer port: stub for reconfig.vhdl (Xilinx ICAPE2 bitstream reconfig).
-- There is no flash slot reconfiguration on MiSTer.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
entity reconfig is
  port (
    clock : in std_logic;
    reg_num : in unsigned(4 downto 0) := "01001";
    trigger_reconfigure : in std_logic;
    reconfigure_address : in unsigned(31 downto 0) := x"00000000";
    boot_address : out unsigned(31 downto 0) := x"FFFFFFFF"
    );
end reconfig;
architecture rtl of reconfig is
begin
  boot_address <= x"FFFFFFFF";
end rtl;
