`include "timing_params.vh"

// Coordinate authority: 窗内零基刻度不动；窗外（四处消隐肩）听边裁决。
// blank_hold=0 → xy_blank_zero：四处消隐读数强制为零。
// blank_hold=1 → xy_blank_hold：四处消隐读数粘住进消隐前最后一格合法坐标。
// 粘末值只用时钟沿寄存器保存，不产生任何锁存器。
module origin_pick (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire [`X_W-1:0]      pix_x_raw,
    input  wire [`Y_W-1:0]      pix_y_raw,
    input  wire                 in_active,
    input  wire                 blank_hold,
    output reg  [`X_W-1:0]      pix_x,
    output reg  [`Y_W-1:0]      pix_y
);
    reg [`X_W-1:0] hold_x;
    reg [`Y_W-1:0] hold_y;

    // 仅在有效窗内更新粘末值；消隐期间冻结，复位回零。
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hold_x <= {`X_W{1'b0}};
            hold_y <= {`Y_W{1'b0}};
        end else if (in_active) begin
            hold_x <= pix_x_raw;
            hold_y <= pix_y_raw;
        end
    end

    // 全分支赋值的组合选择，综合只会得到多路器，不会推断锁存器。
    always @(*) begin
        if (in_active) begin
            pix_x = pix_x_raw;
            pix_y = pix_y_raw;
        end else if (blank_hold) begin
            pix_x = hold_x;
            pix_y = hold_y;
        end else begin
            pix_x = {`X_W{1'b0}};
            pix_y = {`Y_W{1'b0}};
        end
    end
endmodule
