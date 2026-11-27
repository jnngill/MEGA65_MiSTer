-- MEGA65 MiSTer port: replacement for the generated hyppo.vhdl
-- 16KB hypervisor ROM/RAM (writable, like the original).
-- Contents: mif/hyppo.mif = HICKUP.M65 (tools/build_roms.sh). A newer
-- HICKUP.M65 on the SD card is loaded by hyppo itself at boot.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library altera_mf;
use altera_mf.altera_mf_components.all;

entity hyppo is
  port (Clk       : in std_logic;
        address   : in std_logic_vector(13 downto 0);
        address_i : in std_logic_vector(13 downto 0);
        we        : in std_logic;
        cs        : in std_logic;
        data_i    : in std_logic_vector(7 downto 0);
        data_o    : out std_logic_vector(7 downto 0)
        );
end hyppo;

architecture rtl of hyppo is
  signal wren : std_logic;
begin
  wren <= cs and we;

  ram : altsyncram
    generic map (
      operation_mode => "DUAL_PORT",
      width_a => 8, widthad_a => 14, numwords_a => 16384,
      width_b => 8, widthad_b => 14, numwords_b => 16384,
      outdata_reg_b => "UNREGISTERED",
      address_reg_b => "CLOCK0", rdcontrol_reg_b => "CLOCK0",
      address_aclr_b => "NONE", outdata_aclr_b => "NONE",
      clock_enable_input_a => "BYPASS", clock_enable_input_b => "BYPASS",
      clock_enable_output_b => "BYPASS",
      read_during_write_mode_mixed_ports => "DONT_CARE",
      power_up_uninitialized => "FALSE",
      init_file => "rtl/port/mif/hyppo.mif",
      intended_device_family => "Cyclone V",
      lpm_type => "altsyncram"
      )
    port map (
      clock0 => Clk,
      address_a => address_i, data_a => data_i, wren_a => wren,
      address_b => address, q_b => data_o
      );
end rtl;
