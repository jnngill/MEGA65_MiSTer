-- MEGA65 MiSTer port: expansion ("attic") RAM in the DE10-Nano DDR3, through
-- the MiSTer DDRAM Avalon-MM port (64-bit words), so that the core does not
-- need a SDRAM board.
--
-- Same interface towards slow_devices as sdram_controller.vhdl /
-- hyperram.vhdl: level read/write requests latched while idle, a toggle when
-- read data is ready, busy while a request is in progress, and the 8-byte
-- "current cache line" (with next/previous line prefetch) that slow_devices
-- uses to answer sequential reads without waiting.
--
-- Everything runs on pixelclock (81 MHz), the clock of the slow_devices side,
-- which is also used as DDRAM_CLK.
--
-- Address map: expansion RAM byte address A is DDR3 byte address
-- base_mb * 1MB + (A mod 2**size_log2). Defaults: $30000000, 64MB (the upper
-- half of the 1GB of the DE10-Nano, free for cores). The Chameleon96 has
-- 512MB and uses a smaller window lower down. Addresses with bit 26 set are
-- not RAM and read back "DDR3R" plus the read/write counters, like the SDRAM
-- controller does.
library IEEE;
use IEEE.STD_LOGIC_1164.all;
use ieee.numeric_std.all;
use work.cputypes.all;

entity ddr3_attic is
  generic (
    base_mb   : natural := 768;   -- DDR3 address of the attic RAM, in MB
    size_log2 : natural := 26     -- attic RAM size: 2**size_log2 bytes
    );
  port (
    clk           : in  std_logic;  -- pixelclock
    reset         : in  std_logic;  -- active high

    read_request  : in  std_logic;
    write_request : in  std_logic;
    address       : in  unsigned(26 downto 0);
    wdata         : in  unsigned(7 downto 0);
    rdata         : out unsigned(7 downto 0) := x"00";
    data_ready_toggle : out std_logic := '0';
    busy          : out std_logic;

    current_cache_line                          : out   cache_row_t           := (others => (others => '0'));
    current_cache_line_address                  : inout unsigned(26 downto 3) := (others => '0');
    current_cache_line_valid                    : out   std_logic             := '0';
    expansionram_current_cache_line_next_toggle : in    std_logic             := '0';
    expansionram_current_cache_line_prev_toggle : in    std_logic             := '0';

    -- MiSTer DDRAM (Avalon-MM, 64-bit word addresses)
    ddram_busy       : in  std_logic;
    ddram_burstcnt   : out std_logic_vector(7 downto 0);
    ddram_addr       : out std_logic_vector(28 downto 0);
    ddram_dout       : in  std_logic_vector(63 downto 0);
    ddram_dout_ready : in  std_logic;
    ddram_rd         : out std_logic := '0';
    ddram_din        : out std_logic_vector(63 downto 0);
    ddram_be         : out std_logic_vector(7 downto 0);
    ddram_we         : out std_logic := '0'
    );
end ddr3_attic;

architecture rtl of ddr3_attic is

  type state_t is (IDLE, READ_REQ, READ_WAIT, WRITE_REQ, NONRAM_READ);
  signal state : state_t := IDLE;

  signal busy_int     : std_logic := '0';
  signal latched_addr : unsigned(26 downto 0) := (others => '0');
  signal wdata_latched : unsigned(7 downto 0) := x"00";
  signal silent_read  : std_logic := '0';
  signal ready_toggle : std_logic := '0';

  signal line_valid   : std_logic := '0';
  signal wr_seen      : std_logic := '0';  -- write arrived during a read
  signal line_addr    : unsigned(26 downto 3) := (others => '0');
  signal line_data    : cache_row_t := (others => (others => '0'));

  signal prev_next_toggle : std_logic := '0';
  signal prev_prev_toggle : std_logic := '0';
  signal next_toggle_drive : std_logic := '0';
  signal prev_toggle_drive : std_logic := '0';

  -- Requests are one-cycle pulses from slow_devices: keep them until served
  signal pend_rd   : std_logic := '0';
  signal pend_wr   : std_logic := '0';
  signal pend_addr : unsigned(26 downto 0) := (others => '0');
  signal pend_data : unsigned(7 downto 0) := x"00";

  signal read_jobs  : unsigned(7 downto 0) := x"00";
  signal write_jobs : unsigned(7 downto 0) := x"00";

  -- DDRAM word (8 bytes) address of attic line l (byte address l*8)
  function ddr_word(l : unsigned(26 downto 3)) return std_logic_vector is
    variable r : unsigned(28 downto 0);
  begin
    r := shift_left(to_unsigned(base_mb, 29), 17);
    r := r + resize(l(size_log2 - 1 downto 3), 29);
    return std_logic_vector(r);
  end function;

begin

  -- Also busy in the cycle where a new request arrives, so that slow_devices
  -- never sees the controller idle while it is latching.
  busy <= busy_int or pend_rd or pend_wr or read_request or write_request;

  current_cache_line         <= line_data;
  current_cache_line_address <= line_addr;
  current_cache_line_valid   <= line_valid;
  data_ready_toggle          <= ready_toggle;

  ddram_burstcnt <= x"01";

  process(clk)
    variable byte_idx : integer range 0 to 7;
  begin
    if rising_edge(clk) then

      next_toggle_drive <= expansionram_current_cache_line_next_toggle;
      prev_toggle_drive <= expansionram_current_cache_line_prev_toggle;

      if (read_request = '1' or write_request = '1') and pend_rd = '0' and pend_wr = '0' then
        pend_rd   <= read_request and not write_request;
        pend_wr   <= write_request and not read_request;
        pend_addr <= address;
        pend_data <= wdata;
        -- A write makes the cache line stale right away (it is read by
        -- slow_devices and the CPU while the write waits its turn); the
        -- next read reloads it.
        if write_request = '1' then
          line_valid <= '0';
          wr_seen <= '1';
        end if;
      end if;

      if reset = '1' then
        pend_rd  <= '0';
        pend_wr  <= '0';
        state    <= IDLE;
        busy_int <= '0';
        ddram_rd <= '0';
        ddram_we <= '0';
      else
        case state is
          when IDLE =>
            if pend_rd = '1' then
              pend_rd      <= '0';
              busy_int     <= '1';
              latched_addr <= pend_addr;
              silent_read  <= '0';
              if pend_addr(26) = '1' then
                state <= NONRAM_READ;
              elsif line_valid = '1' and line_addr = pend_addr(26 downto 3) then
                -- Already in the cache line: answer straight away
                rdata        <= line_data(to_integer(pend_addr(2 downto 0)));
                ready_toggle <= not ready_toggle;
                busy_int     <= '0';
              else
                ddram_addr <= ddr_word(pend_addr(26 downto 3));
                ddram_rd   <= '1';
                state      <= READ_REQ;
              end if;
            elsif pend_wr = '1' then
              pend_wr <= '0';
              if pend_addr(26) = '0' then
                busy_int      <= '1';
                latched_addr  <= pend_addr;
                wdata_latched <= pend_data;
                byte_idx := to_integer(pend_addr(2 downto 0));
                ddram_addr <= ddr_word(pend_addr(26 downto 3));
                ddram_din  <= (others => '0');
                ddram_din(byte_idx*8+7 downto byte_idx*8) <= std_logic_vector(pend_data);
                ddram_be   <= (others => '0');
                ddram_be(byte_idx) <= '1';
                ddram_we   <= '1';
                state      <= WRITE_REQ;
              end if;
            elsif prev_toggle_drive /= prev_prev_toggle then
              -- slow_devices asks for the previous line (silent prefetch)
              prev_prev_toggle <= prev_toggle_drive;
              if line_addr(25 downto 3) /= 0 then
                busy_int     <= '1';
                silent_read  <= '1';
                latched_addr <= (line_addr - 1) & "000";
                ddram_addr   <= ddr_word(line_addr - 1);
                ddram_rd     <= '1';
                state        <= READ_REQ;
              end if;
            elsif next_toggle_drive /= prev_next_toggle then
              -- ... or the next one
              prev_next_toggle <= next_toggle_drive;
              busy_int     <= '1';
              silent_read  <= '1';
              latched_addr <= (line_addr + 1) & "000";
              ddram_addr   <= ddr_word(line_addr + 1);
              ddram_rd     <= '1';
              state        <= READ_REQ;
            end if;

          when READ_REQ =>
            if ddram_busy = '0' then
              -- read accepted now: data is from after any earlier write
              wr_seen <= write_request;
            end if;
            if ddram_busy = '0' then
              ddram_rd <= '0';
              state    <= READ_WAIT;
            end if;

          when READ_WAIT =>
            if ddram_dout_ready = '1' then
              read_jobs <= read_jobs + 1;
              for b in 0 to 7 loop
                line_data(b) <= unsigned(ddram_dout(b*8+7 downto b*8));
              end loop;
              line_addr  <= latched_addr(26 downto 3);
              -- not valid if a write came in while this read was going on
              line_valid <= not (wr_seen or write_request);
              if silent_read = '0' then
                byte_idx := to_integer(latched_addr(2 downto 0));
                rdata        <= unsigned(ddram_dout(byte_idx*8+7 downto byte_idx*8));
                ready_toggle <= not ready_toggle;
              end if;
              busy_int <= '0';
              state    <= IDLE;
            end if;

          when WRITE_REQ =>
            if ddram_busy = '0' then
              ddram_we   <= '0';
              write_jobs <= write_jobs + 1;
              busy_int   <= '0';
              state      <= IDLE;
            end if;

          when NONRAM_READ =>
            case latched_addr(7 downto 0) is
              when x"00" => rdata <= x"44";  -- D
              when x"01" => rdata <= x"44";  -- D
              when x"02" => rdata <= x"52";  -- R
              when x"03" => rdata <= x"33";  -- 3
              when x"04" => rdata <= x"52";  -- R
              when x"05" => rdata <= read_jobs;
              when x"06" => rdata <= write_jobs;
              when others => rdata <= x"42";
            end case;
            ready_toggle <= not ready_toggle;
            busy_int     <= '0';
            state        <= IDLE;
        end case;
      end if;
    end if;
  end process;

end rtl;
