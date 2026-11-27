derive_pll_clocks
derive_clock_uncertainty

# core specific constraints

# SD card emulation: MISO is produced in the 162 MHz SPI sampling domain and
# read by the MEGA65 SD controller one SCLK phase later (several CPU clocks).
set_false_path -from [get_registers {*|sd_card_m65:sd_card|miso*}] -to [get_registers {*|SdCardCtrl:sd0|*}]
