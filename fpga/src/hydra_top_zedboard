//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra_top_zedboard.sv
//
//////////////////////////////////////////////////////////////////////////////////////////////////

`timescale 1ns/1ps
import hydra_pkg::*;

module hydra_top_zedboard(
    input logic clk,
    input logic rst_n,
    output logic HREADYOUT_s

);


    // Internal AHB-Lite Slave signals (tied to safe idle states)
    logic                  hydra_HSEL   = 1'b0;
    logic [ADDR_WIDTH-1:0] HADDR_s      = '0;
    logic [DATA_WIDTH-1:0] HWDATA_s     = '0;
    logic                  HWRITE_s     = 1'b0;
    logic [           1:0] HTRANS_s     = 2'b00;
    logic                  HREADY_s     = 1'b1;
    logic [DATA_WIDTH-1:0] HRDATA_s;
    //logic                  HREADYOUT_s;
    logic                  HRESP_s;

    // Internal AHB-Lite Master signals
    logic [  ADDR_WIDTH-1:0] HADDR_m;
    logic [             2:0] HBURST_m;
    logic [             2:0] HSIZE_m;
    logic [             1:0] HTRANS_m;
    logic [  DATA_WIDTH-1:0] HWDATA_m;
    logic [DATA_WIDTH/8-1:0] HWSTRB_m;
    logic                    HWRITE_m;
    logic [             3:0] HPROT_m;
    logic                    HMASTLOCK_m;
    logic [  DATA_WIDTH-1:0] HRDATA_m     = '0;
    logic                    HREADY_m     = 1'b1; 
    logic                    HRESP_m      = 1'b0;

    // 
    logic HTRANS1_cpu = 1'b0;
    logic hydra_grant;
    logic irq_hydra;

    // instantiate HYDRA
    hydra_top #(
        .MMR_BASE      ('h2000_0000),
        .MMR_RANGE     ('h0000_0FFF),
        .SCRATCH_BASE  ('h2001_0000),
        .SCRATCH_RANGE ('h0000_7FFF)
    ) hydra (
        .clk         (clk),
        .rst_n       (rst_n),

        // Slave port
        .hydra_HSEL  (hydra_HSEL),
        .HADDR_s     (HADDR_s),
        .HWDATA_s    (HWDATA_s),
        .HWRITE_s    (HWRITE_s),
        .HTRANS_s    (HTRANS_s),
        .HREADY_s    (HREADY_s),
        .HRDATA_s    (HRDATA_s),
        .HREADYOUT_s (HREADYOUT_s),
        .HRESP_s     (HRESP_s),

        // Master port
        .HADDR_m     (HADDR_m),
        .HBURST_m    (HBURST_m),
        .HSIZE_m     (HSIZE_m),
        .HTRANS_m    (HTRANS_m),
        .HWDATA_m    (HWDATA_m),
        .HWSTRB_m    (HWSTRB_m),
        .HWRITE_m    (HWRITE_m),
        .HPROT_m     (HPROT_m),
        .HMASTLOCK_m (HMASTLOCK_m),
        .HRDATA_m    (HRDATA_m),
        .HREADY_m    (HREADY_m),
        .HRESP_m     (HRESP_m),

        // Arbitration & Interrupt
        .HTRANS1_cpu (HTRANS1_cpu),
        .hydra_grant (hydra_grant),
        .irq_hydra   (irq_hydra)
    );

endmodule
