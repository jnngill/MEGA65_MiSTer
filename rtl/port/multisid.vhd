-- MEGA65 MiSTer port: replacement for src/vhdl/multisid.vhdl.
--
-- Same interface as the upstream multisid, but the four SIDs are the ones from
-- rampa069/verilog-mos-sid in a single sid_quad block (one shared filter and
-- one shared table of 6581 cutoff curves).
--
-- Kept from the upstream multisid / sid6581:
--   * per-SID panning registers $1D/$1E (SuperSID mode, sid_mode(4)) and the
--     panning pre-mixer to the left/right channels;
--   * register loopback ($FF65xxx);
--   * open-bus read of write-only registers.
-- Filter coefficient table ($FF60000-$FF60FFF): the MEGA65 curve is identical
-- to bank 2 of rampa069's tables (same units, twice the resolution), so it is
-- not stored again. Writes go to bank 2 (one entry of every two); reads
-- return $FF.
--
-- Copyright (C) 2026 Shaeon (Carlos Palmero). Mixer functions from
-- multisid.vhdl of MEGA65/mega65-core (LGPL-3.0).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity multisid is
  port (
    cpuclock, phi0_1mhz, reset_high, w : in std_logic;
    leftsid_cs, rightsid_cs, frontsid_cs, backsid_cs, filter_cs : in std_logic;
    leftsid_out, rightsid_out, frontsid_out, backsid_out : out signed(17 downto 0);
    supersid_w1_cs, supersid_w2_cs, supersid_w3_cs, supersid_w4_cs : in std_logic;
    reg_loopback_cs : in std_logic;
    data_i : in std_logic_vector(7 downto 0);
    data_o : out std_logic_vector(7 downto 0);
    sid_mode : in unsigned(4 downto 0);
    address : in unsigned(11 downto 0);
    potl_x, potr_x, potl_y, potr_y : in unsigned(7 downto 0);
    leftsid_combined, rightsid_combined : out signed(17 downto 0)
    );
end entity multisid;

architecture rtl of multisid is

  component sid_quad is
    generic (MULTI_FILTERS : integer := 1);
    port (
      reset    : in  std_logic;
      clk      : in  std_logic;
      ce_1m    : in  std_logic;
      cs       : in  std_logic_vector(3 downto 0);
      we       : in  std_logic;
      loopback : in  std_logic;
      addr     : in  std_logic_vector(4 downto 0);
      data_in  : in  std_logic_vector(7 downto 0);
      data_out : out std_logic_vector(7 downto 0);
      fc_offset : in std_logic_vector(12 downto 0);
      pot_x0, pot_y0, pot_x1, pot_y1, pot_x2, pot_y2, pot_x3, pot_y3 : in std_logic_vector(7 downto 0);
      audio0, audio1, audio2, audio3 : out std_logic_vector(17 downto 0);
      mode     : in  std_logic_vector(3 downto 0);
      cfg      : in  std_logic_vector(1 downto 0);
      ld_clk   : in  std_logic;
      ld_addr  : in  std_logic_vector(11 downto 0);
      ld_data  : in  std_logic_vector(15 downto 0);
      ld_wr    : in  std_logic
      );
  end component;

  subtype signed18 is signed(17 downto 0);
  subtype unsigned8 is unsigned(7 downto 0);

  function multiply_by_volume_coefficient(value : signed(17 downto 0);
                                          volume : unsigned(7 downto 0))
    return signed18 is
    variable value_unsigned : unsigned(17 downto 0);
    variable result_unsigned : unsigned(26 downto 0);
    variable result : signed(17 downto 0);
  begin
    if volume = x"00" then
      return o"000000";
    end if;
    if value(17) = '1' then
      value_unsigned := unsigned((not value) + 1);
    else
      value_unsigned := unsigned(value);
    end if;
    result_unsigned := value_unsigned * (('0' & volume) + 1);
    if value(17) = '1' then
      result_unsigned(25 downto 8) := (not result_unsigned(25 downto 8)) + 1;
    end if;
    result := signed(result_unsigned(25 downto 8));
    return result;
  end function;

  function add_with_ovf(a : signed(18 downto 0); b : signed(18 downto 0))
    return signed18 is
    variable add_result : signed(18 downto 0);
  begin
    add_result := a + b;
    if add_result(18) /= add_result(17) then
      if add_result(18) = '1' then
        add_result(17 downto 0) := o"400000";
      else
        add_result(17 downto 0) := o"377777";
      end if;
    end if;
    return add_result(17 downto 0);
  end function;

  function mix_outputs(a, b, c, d : signed18;
                       coeffa, coeffb, coeffc, coeffd : unsigned8)
    return signed18 is
    variable add_result : signed(17 downto 0);
  begin
    add_result := add_with_ovf(resize(multiply_by_volume_coefficient(a, coeffa), 19),
                               resize(multiply_by_volume_coefficient(b, coeffb), 19));
    add_result := add_with_ovf(resize(add_result, 19),
                               resize(multiply_by_volume_coefficient(c, coeffc), 19));
    add_result := add_with_ovf(resize(add_result, 19),
                               resize(multiply_by_volume_coefficient(d, coeffd), 19));
    return add_result;
  end function;

  -- SID order inside sid_quad: 0 = left, 1 = right, 2 = front, 3 = back
  signal cs4 : std_logic_vector(3 downto 0);
  signal quad_do : std_logic_vector(7 downto 0);
  signal a0, a1, a2, a3 : std_logic_vector(17 downto 0);
  signal leftsid_audio, rightsid_audio, frontsid_audio, backsid_audio : signed(17 downto 0);

  type pan_t is array (0 to 3) of unsigned(7 downto 0);
  constant PAN_L_RESET : pan_t := (x"FF", x"00", x"FF", x"00");
  constant PAN_R_RESET : pan_t := (x"00", x"FF", x"00", x"FF");
  signal pan_l : pan_t := PAN_L_RESET;
  signal pan_r : pan_t := PAN_R_RESET;

  signal phi_last, ce_1m : std_logic := '0';
  signal reset_buffer : std_logic := '1';

  signal coef_lo : std_logic_vector(7 downto 0) := x"00";
  signal ld_wr : std_logic := '0';
  signal ld_addr : std_logic_vector(11 downto 0) := (others => '0');
  signal ld_data : std_logic_vector(15 downto 0) := (others => '0');

  signal sel : integer range 0 to 3;
  signal any_cs : std_logic;

begin

  cs4 <= backsid_cs & frontsid_cs & rightsid_cs & leftsid_cs;
  any_cs <= leftsid_cs or rightsid_cs or frontsid_cs or backsid_cs;
  sel <= 0 when leftsid_cs = '1' else
         1 when rightsid_cs = '1' else
         2 when frontsid_cs = '1' else 3;

  sids: sid_quad
    generic map (MULTI_FILTERS => 1)
    port map (
      reset    => reset_buffer,
      clk      => cpuclock,
      ce_1m    => ce_1m,
      cs       => cs4,
      we       => w,
      loopback => reg_loopback_cs,
      addr     => std_logic_vector(address(4 downto 0)),
      data_in  => data_i,
      data_out => quad_do,
      fc_offset => (others => '0'),
      pot_x0 => std_logic_vector(potl_x), pot_y0 => std_logic_vector(potl_y),
      pot_x1 => std_logic_vector(potr_x), pot_y1 => std_logic_vector(potr_y),
      pot_x2 => std_logic_vector(potl_x), pot_y2 => std_logic_vector(potl_y),
      pot_x3 => std_logic_vector(potr_x), pot_y3 => std_logic_vector(potr_y),
      audio0 => a0, audio1 => a1, audio2 => a2, audio3 => a3,
      mode     => std_logic_vector(sid_mode(3 downto 0)),
      cfg      => "10",              -- bank 2 = the MEGA65 6581 curve
      ld_clk   => cpuclock,
      ld_addr  => ld_addr,
      ld_data  => ld_data,
      ld_wr    => ld_wr
      );

  leftsid_audio  <= signed(a0);
  rightsid_audio <= signed(a1);
  frontsid_audio <= signed(a2);
  backsid_audio  <= signed(a3);

  -- Shared data bus, resolved in iomapper like the upstream one.
  data_o <= std_logic_vector(pan_l(sel)) when any_cs = '1' and sid_mode(4) = '1'
                                              and address(4 downto 0) = "11101" else
            std_logic_vector(pan_r(sel)) when any_cs = '1' and sid_mode(4) = '1'
                                              and address(4 downto 0) = "11110" else
            quad_do when any_cs = '1' else
            x"FF" when filter_cs = '1' else
            (others => 'Z');

  process (cpuclock)
  begin
    if rising_edge(cpuclock) then
      reset_buffer <= reset_high;

      -- 1 MHz SID clock enable from the phi0 clock signal
      phi_last <= phi0_1mhz;
      ce_1m <= phi0_1mhz and not phi_last;

      -- SuperSID panning registers
      if reset_buffer = '1' then
        pan_l <= PAN_L_RESET;
        pan_r <= PAN_R_RESET;
      elsif w = '1' and any_cs = '1' and sid_mode(4) = '1' then
        if address(4 downto 0) = "11101" then
          pan_l(sel) <= unsigned(data_i);
        elsif address(4 downto 0) = "11110" then
          pan_r(sel) <= unsigned(data_i);
        end if;
      end if;

      -- Filter coefficient table: 2048 x 16 bit, little endian. Entry e goes
      -- to entry e/2 of bank 2 (ld_addr 1024 + e/2); odd entries are dropped.
      ld_wr <= '0';
      if filter_cs = '1' and w = '1' then
        if address(0) = '0' then
          coef_lo <= data_i;
        elsif address(1) = '0' then
          ld_addr <= std_logic_vector(to_unsigned(1024, 12) + resize(address(11 downto 2), 12));
          ld_data <= data_i & coef_lo;
          ld_wr <= '1';
        end if;
      end if;

      leftsid_combined <= mix_outputs(leftsid_audio, frontsid_audio, rightsid_audio, backsid_audio,
                                      pan_l(0), pan_l(2), pan_l(1), pan_l(3));
      rightsid_combined <= mix_outputs(leftsid_audio, frontsid_audio, rightsid_audio, backsid_audio,
                                       pan_r(0), pan_r(2), pan_r(1), pan_r(3));
    end if;
  end process;

  leftsid_out  <= leftsid_audio;
  rightsid_out <= rightsid_audio;
  frontsid_out <= frontsid_audio;
  backsid_out  <= backsid_audio;

end architecture rtl;
