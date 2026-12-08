// ============================================================================
// color_gen (dithered)
//   Even rainbow across the screen: magenta-purple (left) to red (right).
//   Between neighboring rainbow colors, pixels are mixed in a 2x2 pattern,
//   giving 4 apparent shades per step:
//     BITS = 2 (VGA Playground): 16 real colors  ->  ~61 apparent shades
//     BITS = 4 (Nexys A7):       76 real colors  -> ~301 apparent shades
// ============================================================================
module color_gen #(
    parameter BITS  = 2,         // bits per color channel
    parameter WIDTH = 640        // positions the rainbow spreads over
) (
    input  wire [9:0]       pos,        // position along the rainbow (e.g. x0)
    input  wire [9:0]       px, py,     // pixel coordinates, for the dither pattern
    output reg  [BITS-1:0]  r, g, b
);
    localparam L = (1 << BITS) - 1;     // maximum level: 3 or 15
    localparam N = 5 * L + 1;           // real rainbow colors

    // ---- position -> color, with 4 sub-steps between neighbors ----
    wire [17:0] fine = (pos * ((N - 1) * 4)) / WIDTH;   // 0 .. (N-1)*4 - 1
    wire [15:0] base = fine >> 2;                       // the real color below
    wire [1:0]  frac = fine[1:0];                       // how far toward the next one

    // ---- 2x2 dither pattern: thresholds 0,2 / 3,1 ----
    wire [1:0]  thr      = {px[0] ^ py[0], py[0]};
    wire        use_next = (frac > thr);                // pick the next color for some pixels
    wire [15:0] idx      = base + use_next;

    // ---- index -> rainbow color ----
    wire [2:0]      seg = idx / L;
    wire [BITS-1:0] t   = idx % L;
    always @(*) begin
        case (seg)
            3'd0:    begin r = L - t; g = 0;     b = L;     end   // purple -> blue
            3'd1:    begin r = 0;     g = t;     b = L;     end   // blue -> cyan
            3'd2:    begin r = 0;     g = L;     b = L - t; end   // cyan -> green
            3'd3:    begin r = t;     g = L;     b = 0;     end   // green -> yellow
            3'd4:    begin r = L;     g = L - t; b = 0;     end   // yellow -> orange -> red
            default: begin r = L;     g = 0;     b = 0;     end   // red
        endcase
    end
endmodule
