-- MEGA65 MiSTer port: replacement for src/vhdl/ram32x1024.vhdl (palette RAM).
-- The upstream version writes a shared RAM signal from two processes with
-- byte enables, which Quartus cannot infer (error 10028). This one uses an
-- altsyncram true dual port block: port A = CPU read/write with byte enables,
-- port B = video read. Port B writes are not used by the MEGA65 (web = 0).
-- Initial contents (default palettes): mif/palette.mif (tools/build_roms.sh).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library altera_mf;
use altera_mf.altera_mf_components.all;

entity ram32x1024 is
  generic (
    SIZE       : integer := 1024;
    ADDR_WIDTH : integer := 10;
    COL_WIDTH  : integer := 8;
    NB_COL     : integer := 4
    );
  port (
    clka  : in  std_logic;
    ena   : in  std_logic;
    wea   : in  std_logic_vector(NB_COL-1 downto 0);
    addra : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    dina  : in  std_logic_vector(NB_COL*COL_WIDTH-1 downto 0);
    douta : out std_logic_vector(NB_COL*COL_WIDTH-1 downto 0);
    clkb  : in  std_logic;
    web   : in  std_logic_vector(NB_COL-1 downto 0);
    addrb : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    dinb  : in  std_logic_vector(NB_COL*COL_WIDTH-1 downto 0);
    doutb : out std_logic_vector(NB_COL*COL_WIDTH-1 downto 0)
    );
end ram32x1024;

architecture rtl of ram32x1024 is
  signal wren_a : std_logic;
begin
  wren_a <= '1' when ena = '1' and wea /= (wea'range => '0') else '0';

  ram : altsyncram
    generic map (
      operation_mode => "BIDIR_DUAL_PORT",
      width_a => NB_COL*COL_WIDTH, widthad_a => ADDR_WIDTH, numwords_a => SIZE,
      width_b => NB_COL*COL_WIDTH, widthad_b => ADDR_WIDTH, numwords_b => SIZE,
      width_byteena_a => NB_COL, byte_size => COL_WIDTH,
      width_byteena_b => 1,
      outdata_reg_a => "UNREGISTERED", outdata_reg_b => "UNREGISTERED",
      address_reg_b => "CLOCK1", indata_reg_b => "CLOCK1", wrcontrol_wraddress_reg_b => "CLOCK1",
      clock_enable_input_a => "BYPASS", clock_enable_input_b => "BYPASS",
      clock_enable_output_a => "BYPASS", clock_enable_output_b => "BYPASS",
      read_during_write_mode_port_a => "NEW_DATA_NO_NBE_READ",
      read_during_write_mode_port_b => "NEW_DATA_NO_NBE_READ",
      power_up_uninitialized => "FALSE",
      init_file => "rtl/port/mif/palette.mif",
      intended_device_family => "Cyclone V",
      lpm_type => "altsyncram"
      )
    port map (
      clock0 => clka,
      address_a => addra,
      data_a => dina,
      byteena_a => wea,
      wren_a => wren_a,
      q_a => douta,
      clock1 => clkb,
      address_b => addrb,
      data_b => dinb,
      wren_b => '0',
      q_b => doutb
      );
end rtl;
