// MEGA65 MiSTer port: replacement for the generated monitor_mem.v
// 4KB RAM for the UART monitor CPU (non-blocking, so it infers block RAM).
module monitormem(clk, we, addr, di, do);
input clk;
input we;
input [11:0] addr;
input [7:0] di;
output reg [7:0] do;
reg [7:0] ram [0:4095];
always @(posedge clk) begin
    if (we) ram[addr] <= di;
    do <= ram[addr];
end
endmodule
