`include "timing_params.vh"

// Active pixel window + zero-based coordinates inside the window.
// 窗外坐标的处置（驱零/粘末）统一交给 origin_pick 裁决，本模块只给原始零基刻度。
module active_window (
    input  wire [`X_W:0]        h_count,
    input  wire [`Y_W:0]        v_count,
    output wire                 de,
    output wire [`X_W-1:0]      pix_x,
    output wire [`Y_W-1:0]      pix_y
);
    wire h_active;
    wire v_active;
    localparam integer H0 = `H_SYNC_W + `H_BACK_W;
    localparam integer V0 = `V_SYNC_W + `V_BACK_W;

    assign h_active = (h_count >= H0) && (h_count < (H0 + `H_ACTIVE_W));
    assign v_active = (v_count >= V0) && (v_count < (V0 + `V_ACTIVE_W));
    assign de = h_active & v_active;

    // 窗内零基起算的规矩不动；窗外不再就地清零，交由 origin_pick 听边裁决。
    assign pix_x = h_count - H0;
    assign pix_y = v_count - V0;
endmodule
