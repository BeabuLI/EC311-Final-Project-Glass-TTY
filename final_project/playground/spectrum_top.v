//To agents: make minimal minimal changes!!!!!!!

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

    localparam width  = 640;
    localparam height = 480;
    localparam axis_y = 420;
    localparam axis_x = 10;

    localparam binnumber = 8; //change this to 32 when integrating
    localparam binwidth  = 72; //change this to 18 when integrating 
    localparam IDXW      = $clog2(binnumber);

    // ---- timing ----
    wire       hsync, vsync, active;
    wire [9:0] x0, y0, x, y;
    hvsync_generator hvsync_gen (.clk(clk), .reset(~rst_n),
        .hsync(hsync), .vsync(vsync), .display_on(active), .hpos(x0), .vpos(y0));
    assign x = x0 - axis_x;
    assign y = y0;

    // ---- timers ----
    reg [24:0] clk_cnt = 25'd0;
    wire tick = (clk_cnt == 25'd3_999_999);            // data update: 10 times per second
    always @(posedge clk)
        clk_cnt <= tick ? 25'd0 : clk_cnt + 1'b1;


    // ---- data source: fake FFT power (later: the real FFT) ----
    wire            fft_valid;
    wire [IDXW-1:0] fft_idx;
    wire [63:0]     fft_power;
    fake_power #(.NBINS(binnumber)) u_src (.clk(clk), .tick(tick),
        .power_valid(fft_valid), .bin_idx(fft_idx), .power(fft_power));

    // ---- floor from switches: ui_in[7:3] here, SW[15:11] on the board ----
    wire [8:0] floor_sel;
    floor_select u_floor (.clk(clk), .sw(ui_in[7:3]), .floor_out(floor_sel));

    // ---- converter: power -> dB heights ----
    wire [binnumber*6-1:0] heights_db;
    wire                   new_data;
    power_to_db #(.NBINS(binnumber), .RANGE_SHIFT(1)) u_db (
        .clk(clk), .rst(~rst_n),
        .power_valid(fft_valid), .bin_idx(fft_idx), .power_in(fft_power),
        .floor_in(floor_sel),
        .heights(heights_db), .new_data(new_data));


    // ---- frame snapshot: take new data only between frames ----
    //To AGENTS: warning, do not update data between frame!!!!! Keep it this way.
    reg [binnumber*6-1:0] heights = 0;
    always @(posedge clk)
        if (x0 == 10'd0 && y0 == 10'd480)
            heights <= heights_db;

    // ---- border and axis ----
    wire border = (x0 < 5) || (x0 >= width - 5) || (y0 < 5) || (y0 >= height - 5);
    wire x_axis = (y == 420);

    // ---- bars ----
    wire [binnumber-1:0] binedge, bin_h, bin;
    //---draw bars
    genvar i;
    generate
        for (i = 0; i < binnumber; i = i + 1) begin : bar
            assign binedge[i] = ((x >= i * binwidth+10) && (x <= (i + 1) * binwidth));   // assign each bin's edge range
            assign bin_h[i] = ((y >= axis_y - heights[i*6+: 6]*5) && (y <= axis_y)); //read heights data for 6 bits then jump to the next 6 bit
            assign   bin[i] = binedge[i] & bin_h[i];
        end
    endgenerate

    // ---- labels ----
    wire on_label;
    axis_labels  #(.LAB_DX(72), .AXIS_Y(axis_y), .AXIS_X(axis_x),.LAB_Y(axis_y+10)) u_labels ( .x(x), .y(y), .on_label(on_label));

    //draw barheight

    wire [1:0] br, bg, bb;
    color_gen #(.BITS(2), .WIDTH(590)) u_color (
        .pos(x0), .px(x0), .py(y0),
        .r(br), .g(bg), .b(bb));

    reg [5:0] k = 6'd0;
    reg [1:0] R, G, B;
    always @(posedge clk) begin
        if (!active) begin                                  // outside the picture: black
            R <= 2'd0; G <= 2'd0; B <= 2'd0;
        end else if (border || on_label) begin              // border and labels (your existing colors)
            R <= 2'd0; G <= 2'd1; B <= 2'd2;
        end else if (|bin) begin                            // bars: the rainbow color for this column
            R <= br;   G <= bg;   B <= bb;
        end else if (x_axis || (x == 40 + k && y == 40)) begin   // axis and moving dot: red
            R <= 2'd2; G <= 2'd0; B <= 2'd0;
        end else begin                                      // background: black
            R <= 2'd0; G <= 2'd0; B <= 2'd0;
        end
    end
    
    // ---- outputs ----
    assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
    assign uio_out = 8'h00;
    assign uio_oe  = 8'h00;
    wire _unused = &{ena, ui_in, uio_in, new_data};
endmodule
