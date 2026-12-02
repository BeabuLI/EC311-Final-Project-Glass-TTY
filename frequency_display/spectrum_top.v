module spectrum_top (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,      // 25 MHz pixel clock
    input  wire       rst_n
);
    localparam width = 640, height = 480;
    localparam binnumber = 10;
    localparam binwidth  = 600 / binnumber;
    localparam IDXW      = $clog2(binnumber);

    // ---- timing ----
    wire       hsync, vsync, active;
    wire [9:0] x0, y0, x, y;
    hvsync_generator hvsync_gen (.clk(clk), .reset(~rst_n),
        .hsync(hsync), .vsync(vsync), .display_on(active), .hpos(x0), .vpos(y0));
    assign x = x0 - 20;
    assign y = y0;

    // ---- timers ----
    reg [24:0] clk_cnt = 25'd0;
    wire tick = (clk_cnt == 25'd2_499_999);            // data update: 10 times per second
    always @(posedge clk)
        clk_cnt <= tick ? 25'd0 : clk_cnt + 1'b1;

    reg [24:0] dot_cnt = 25'd0;
    wire dot_tick = (dot_cnt == 25'd24_999_999);       // moving dot: once per second
    always @(posedge clk)
        dot_cnt <= dot_tick ? 25'd0 : dot_cnt + 1'b1;

    // ---- data source: fake FFT power (later: the real FFT) ----
    wire            fft_valid;
    wire [IDXW-1:0] fft_idx;
    wire [63:0]     fft_power;

    //delete the following line and replace fake_data with real data input from fft_spectrum, make sure to include
    //both original_power, and filtered_power
    
    fake_power #(.NBINS(binnumber)) u_src (.clk(clk), .tick(tick),
        .power_valid(fft_valid), .bin_idx(fft_idx), .power(fft_power));

    // ---- converter: power -> dB heights ----
    wire [binnumber*6-1:0] heights_db;
    wire                   new_data;
    power_to_db #(.NBINS(binnumber), .FLOOR(200), .RANGE_SHIFT(1)) u_db (
        .clk(clk), .rst(~rst_n),
        .power_valid(fft_valid), .bin_idx(fft_idx), .power_in(fft_power),
        .heights(heights_db), .new_data(new_data));

    // ---- frame snapshot: take new data only between frames ----
    reg [binnumber*6-1:0] heights = 0;
    always @(posedge clk)
        if (x0 == 10'd0 && y0 == 10'd480)
            heights <= heights_db;

    // ---- border and axis ----
    wire border = (x0 < 5) || (x0 >= width - 5) || (y0 < 5) || (y0 >= height - 5);
    wire x_axis = (y == 420);

    // ---- bars ----
    wire [binnumber-1:0] binedge, bin_h, bin;
    genvar i;
    generate
        for (i = 0; i < binnumber; i = i + 1) begin : bar
            localparam LEFT = (i == 0) ? 15 : 5;
            assign binedge[i] = (x >= i * binwidth + LEFT) && (x <= (i + 1) * binwidth);
            assign bin_h[i]   = (y >= 420 - heights[i*6 +: 6] * 5) && (y <= 420);
            assign bin[i]     = binedge[i] & bin_h[i];
        end
    endgenerate

    // ---- labels ----
    wire on_label;
    axis_labels u_labels (.x(x), .y(y), .on_label(on_label));

    //draw barheight
   
    reg [5:0] k = 6'd0;
    reg [1:0] R, G, B;
    always @(posedge clk) begin
      if (tick)
        if (k<binnumber)
          k <= k + 1;
        else k <=0;
        R <= (active && (x_axis || (|bin)) && (!border) || (x==40+k && y==40)) ? 2'b10 : 2'b00;
        B <= (active && border || on_label)           ? 2'b10 : 2'b00;
        G <= (active && (border || on_label))            ? 2'b01 : 2'b00;
    end
    


    // ---- outputs ----
    assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
    assign uio_out = 8'h00;
    assign uio_oe  = 8'h00;
    wire _unused = &{ena, ui_in, uio_in, new_data};
endmodule
