-- MEGA65 MiSTer port: minimal stand-in for the Xilinx UNISIM library.
-- Only the primitives used by the shared MEGA65 sources are provided,
-- as plain wires / generic logic. Compile into library "unisim".
library ieee;
use ieee.std_logic_1164.all;

package vcomponents is
  component bufg
    port (I : in std_logic; O : out std_logic);
  end component;
end package;

library ieee;
use ieee.std_logic_1164.all;
entity bufg is
  port (I : in std_logic; O : out std_logic);
end bufg;
architecture rtl of bufg is
begin
  O <= I;
end rtl;
