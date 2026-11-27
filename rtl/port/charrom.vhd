-- MEGA65 MiSTer port: replacement for the generated charrom.vhdl
-- 4KB VIC-II character ROM, writable by the CPU. Port A: video (Clk, read),
-- port B: CPU (cpuclk, read/write). Explicit altsyncram (inference made
-- two copies). Contents: mif/charrom.mif (tools/build_roms.sh).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library altera_mf;
use altera_mf.altera_mf_components.all;

entity charrom is
  port (Clk        : in std_logic;
        address    : in integer range 0 to 4095;
        cs         : in std_logic;
        data_o     : out std_logic_vector(7 downto 0);
        cpuclk     : in std_logic;
        cpucs      : in std_logic;
        we         : in std_logic;
        cpuaddress : in unsigned(11 downto 0);
        data_i     : in std_logic_vector(7 downto 0);
        cpu_data_o : out std_logic_vector(7 downto 0)
        );
end charrom;

architecture rtl of charrom is
  signal wren_b : std_logic;
begin
  wren_b <= cpucs and we;

  ram : altsyncram
    generic map (
      operation_mode => "BIDIR_DUAL_PORT",
      width_a => 8, widthad_a => 12, numwords_a => 4096,
      width_b => 8, widthad_b => 12, numwords_b => 4096,
      width_byteena_a => 1, width_byteena_b => 1,
      outdata_reg_a => "UNREGISTERED", outdata_reg_b => "UNREGISTERED",
      address_reg_b => "CLOCK1", indata_reg_b => "CLOCK1", wrcontrol_wraddress_reg_b => "CLOCK1",
      clock_enable_input_a => "BYPASS", clock_enable_input_b => "BYPASS",
      clock_enable_output_a => "BYPASS", clock_enable_output_b => "BYPASS",
      read_during_write_mode_port_a => "NEW_DATA_NO_NBE_READ",
      read_during_write_mode_port_b => "NEW_DATA_NO_NBE_READ",
      power_up_uninitialized => "FALSE",
      init_file => "rtl/port/mif/charrom.mif",
      intended_device_family => "Cyclone V",
      lpm_type => "altsyncram"
      )
    port map (
      clock0 => Clk, address_a => std_logic_vector(to_unsigned(address, 12)),
      data_a => (others => '0'), wren_a => '0', q_a => data_o,
      clock1 => cpuclk, address_b => std_logic_vector(cpuaddress),
      data_b => data_i, wren_b => wren_b, q_b => cpu_data_o
      );
end rtl;
