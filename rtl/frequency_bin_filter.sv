`timescale 1ns/1ps

// Natural-order 512-bin complex response, three banks of signed Q2.16 values.
// All pipeline registers freeze together under AXI backpressure.
module frequency_bin_filter #(
    parameter BANK0_FILE = "filter_bank0.mem",
    parameter BANK1_FILE = "filter_bank1.mem",
    parameter BANK2_FILE = "lowpass_250hz.mem"
) (
    input wire clk, rst,
    input wire [1:0] filter_select,
    input wire [63:0] bin_in,
    input wire in_valid, in_last,
    output wire in_ready,
    output wire [63:0] bin_out,
    output wire [63:0] original_bin_out,
    output wire out_valid, out_last,
    input wire out_ready
);
    (* rom_style = "distributed" *) reg [35:0] bank0 [0:511];
    (* rom_style = "distributed" *) reg [35:0] bank1 [0:511];
    (* rom_style = "distributed" *) reg [35:0] bank2 [0:511];
    initial begin
        $readmemh(BANK0_FILE, bank0, 0, 511);
        $readmemh(BANK1_FILE, bank1, 0, 511);
        $readmemh(BANK2_FILE, bank2, 0, 511);
    end

    reg [8:0] bin_index;
    reg [1:0] active_bank;
    wire [1:0] bank = (bin_index == 0) ? filter_select : active_bank;
    // 0 = original LP, 1 = original HP, 2 = 250 Hz LP; 3 is reserved.
    wire [35:0] coefficient = bank == 2'd2 ? bank2[bin_index] :
                             bank == 2'd1 ? bank1[bin_index] : bank0[bin_index];
    wire signed [17:0] h_re = coefficient[17:0];
    wire signed [17:0] h_im = coefficient[35:18];
    wire signed [25:0] x_re = bin_in[25:0];
    wire signed [25:0] x_im = bin_in[57:32];

    reg [2:0] valid_pipe, last_pipe;
    reg signed [43:0] product_rr, product_ii, product_ri, product_ir;
    reg signed [44:0] sum_re, sum_im;
    reg signed [25:0] result_re, result_im;
    reg [63:0] original0, original1, original2;
    wire advance = !valid_pipe[2] || out_ready;
    assign in_ready = advance && !rst;
    assign out_valid = valid_pipe[2] && !rst;
    assign out_last = last_pipe[2];
    assign bin_out = {{6{result_im[25]}}, result_im, {6{result_re[25]}}, result_re};
    assign original_bin_out = original2;

    function automatic signed [25:0] round_and_saturate(input signed [44:0] value);
        reg signed [45:0] scaled;
        begin
            // Round to nearest, ties away from zero, then remove 16 fractional bits.
            scaled = ($signed({value[44], value}) +
                      (value[44] ? 46'sd32767 : 46'sd32768)) >>> 16;
            if (scaled > 46'sd33554431) round_and_saturate = 26'sh1ffffff;
            else if (scaled < -46'sd33554432) round_and_saturate = 26'sh2000000;
            else round_and_saturate = scaled[25:0];
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            bin_index <= 0;
            active_bank <= 0;
            valid_pipe <= 0;
            last_pipe <= 0;
            product_rr <= 0; product_ii <= 0; product_ri <= 0; product_ir <= 0;
            sum_re <= 0; sum_im <= 0;
            result_re <= 0; result_im <= 0;
            original0 <= 0; original1 <= 0; original2 <= 0;
        end else if (advance) begin
            valid_pipe <= {valid_pipe[1:0], in_valid};
            last_pipe <= {last_pipe[1:0], in_last};
            original0 <= bin_in;
            original1 <= original0;
            original2 <= original1;
            if (in_valid) begin
                if (bin_index == 0) active_bank <= filter_select;
                bin_index <= in_last ? 9'd0 : bin_index + 1'b1;
                product_rr <= x_re * h_re;
                product_ii <= x_im * h_im;
                product_ri <= x_re * h_im;
                product_ir <= x_im * h_re;
            end
            sum_re <= $signed({product_rr[43], product_rr}) - $signed({product_ii[43], product_ii});
            sum_im <= $signed({product_ri[43], product_ri}) + $signed({product_ir[43], product_ir});
            result_re <= round_and_saturate(sum_re);
            result_im <= round_and_saturate(sum_im);
        end
    end
endmodule
