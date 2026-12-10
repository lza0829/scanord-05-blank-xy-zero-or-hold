`timescale 1ns/1ps
`include "timing_params.vh"

// 消隐坐标听边对拍（长肩样本：h_back=3 h_front=2 v_back=2 v_front=1）。
// 同一行场时序下并跑两个核，仅 blank_hold 口径相反：
//   核 Z：驱零（xy_blank_zero）；核 H：粘末（xy_blank_hold）。
// 四处消隐肩区（行前肩/行后肩/场前肩/场后肩）逐锚核对，
// 且窗内零基刻度两核必须逐格一致、都从 (0,0) 起算。
// 锚点全部由 DUT 自己的 de 沿与行计数推导，不引入独立参考光束（避免相位差）。
module tb_xy_blank;
    localparam integer X_PEAK = `H_ACTIVE_W - 1;            // 15，末格合法 x
    localparam integer Y_PEAK = `V_ACTIVE_W - 1;            // 7，末格合法 y

    reg clk;
    reg rst_n;
    wire hsync_z, vsync_z, de_z, frame_end_z, mid_fire_z;
    wire hsync_h, vsync_h, de_h, frame_end_h, mid_fire_h;
    wire hsync_m, vsync_m, de_m, frame_end_m, mid_fire_m;
    wire [`X_W-1:0] xz, yz, xh, yh, xm, ym;
    wire [7:0] fid_z, fid_h, fid_m;
    wire [3:0] hbo_z, hfo_z, vbo_z, vfo_z, hbo_h, hfo_h, vbo_h, vfo_h;
    wire [3:0] hbo_m, hfo_m, vbo_m, vfo_m;
    reg mid_arm_m;

    scan_core dut_zero (
        .clk(clk), .rst_n(rst_n),
        .pol_h_low(1'b1), .pol_v_low(1'b1),
        .mid_arm(1'b0), .mid_line(5'd0),
        .porch_load(1'b0), .blank_hold(1'b0),
        .h_back_i(4'd0), .h_front_i(4'd0), .v_back_i(4'd0), .v_front_i(4'd0),
        .hsync(hsync_z), .vsync(vsync_z), .de(de_z),
        .pix_x(xz), .pix_y(yz),
        .frame_end(frame_end_z), .frame_id(fid_z), .mid_fire(mid_fire_z),
        .h_back_o(hbo_z), .h_front_o(hfo_z), .v_back_o(vbo_z), .v_front_o(vfo_z)
    );

    scan_core dut_hold (
        .clk(clk), .rst_n(rst_n),
        .pol_h_low(1'b1), .pol_v_low(1'b1),
        .mid_arm(1'b0), .mid_line(5'd0),
        .porch_load(1'b0), .blank_hold(1'b1),
        .h_back_i(4'd0), .h_front_i(4'd0), .v_back_i(4'd0), .v_front_i(4'd0),
        .hsync(hsync_h), .vsync(vsync_h), .de(de_h),
        .pix_x(xh), .pix_y(yh),
        .frame_end(frame_end_h), .frame_id(fid_h), .mid_fire(mid_fire_h),
        .h_back_o(hbo_h), .h_front_o(hfo_h), .v_back_o(vbo_h), .v_front_o(vfo_h)
    );

    // 第三核：粘末口径 + 中途清场，验证软复位把粘末寄存器一同净零、恢复后重新粘末。
    scan_core dut_mid (
        .clk(clk), .rst_n(rst_n),
        .pol_h_low(1'b1), .pol_v_low(1'b1),
        .mid_arm(mid_arm_m), .mid_line(5'd5),
        .porch_load(1'b0), .blank_hold(1'b1),
        .h_back_i(4'd0), .h_front_i(4'd0), .v_back_i(4'd0), .v_front_i(4'd0),
        .hsync(hsync_m), .vsync(vsync_m), .de(de_m),
        .pix_x(xm), .pix_y(ym),
        .frame_end(frame_end_m), .frame_id(fid_m), .mid_fire(mid_fire_m),
        .h_back_o(hbo_m), .h_front_o(hfo_m), .v_back_o(vbo_m), .v_front_o(vfo_m)
    );

    integer fail;
    integer active_pairs;
    integer h_back_seen, h_front_seen, v_back_seen, v_front_seen;
    integer first_active_seen;
    integer frame_seen;
    integer total_rows_seen;     // 累计有效行数（不复位）；第 1..8 行属首帧，9..16 属第二帧
    integer active_rows_seen;    // 本帧已见有效行数（帧尾清零）
    integer since_de_fall;       // de 拉低后经过的拍数；-1 表示当前在窗内
    integer since_de_rise;       // de 拉高后经过的拍数

    // 第二帧窗：第 9..16 个有效行及其后的消隐拍，到第二次帧尾为止。
    wire frame1 = (frame_seen == 1)
               || ((total_rows_seen > `V_ACTIVE_W) && (frame_seen < 2));
    // 行后肩锚点：de 拉低后第 2 拍（h_back=3，落在后肩中段，同步带之后）。
    wire at_h_back = (since_de_fall == 2);
    // 行前肩锚点：de 拉低当拍（h_front=2 的首拍）。
    wire at_h_front = (since_de_fall == 0);
    // 场后肩锚点：第二帧首条有效行的后肩拍；场前肩锚点：末有效行的前肩拍。
    wire at_v_back  = frame1 && (active_rows_seen == 1) && at_h_back;
    wire at_v_front = frame1 && (active_rows_seen == `V_ACTIVE_W) && at_h_front;
    wire at_h_back_f1  = frame1 && (active_rows_seen >= 1) && (active_rows_seen <= `V_ACTIVE_W) && at_h_back;
    wire at_h_front_f1 = frame1 && (active_rows_seen >= 1) && (active_rows_seen <= `V_ACTIVE_W) && at_h_front;

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    integer prev_de;
    integer mid_fires;
    integer mid_wipe_checked;
    integer mid_recovered;
    initial begin
        fail = 0;
        active_pairs = 0;
        h_back_seen = 0; h_front_seen = 0; v_back_seen = 0; v_front_seen = 0;
        first_active_seen = 0;
        frame_seen = 0;
        total_rows_seen = 0;
        active_rows_seen = 0;
        since_de_fall = -1;
        since_de_rise = 0;
        prev_de = 0;
        mid_fires = 0;
        mid_wipe_checked = 0;
        mid_recovered = 0;
        mid_arm_m = 0;
        rst_n = 0;
        repeat (4) @(posedge clk);
        rst_n = 1;

        // 等粘末核先存进过合法点，再武装中途清场。
        repeat (`H_TOTAL * 4) @(posedge clk);
        mid_arm_m = 1;
        @(posedge clk);
        mid_arm_m = 0;

        // 主两核至少跑满两帧；多出的拍数留给中途核清场后再恢复一帧。
        repeat (`H_TOTAL * `V_TOTAL * 3 + 16) begin
            @(posedge clk);

            // de 沿记账（先记账，后检查）。
            if (de_z && !prev_de) begin
                active_rows_seen = active_rows_seen + 1;   // 新一有效行开始
                total_rows_seen  = total_rows_seen + 1;
                since_de_rise = 0;
                since_de_fall = -1;
            end else if (!de_z && prev_de) begin
                since_de_fall = 0;                          // 窗刚结束，进入行前肩
            end else if (!de_z) begin
                if (since_de_fall >= 0) since_de_fall = since_de_fall + 1;
            end else begin
                since_de_rise = since_de_rise + 1;
            end
            prev_de = de_z;
            if (frame_end_z) begin
                frame_seen = frame_seen + 1;
                active_rows_seen = 0;
            end

            // 两核听同一行场：de 不得因消隐口径分叉而错位。
            if (de_z !== de_h) begin
                $display("BLANK_FAIL de_fork");
                fail = 1;
            end

            if (de_z) begin
                active_pairs = active_pairs + 1;
                first_active_seen = 1;
                // 窗内零基规矩不动，且两核逐格同尺。
                if ((xz !== xh) || (yz !== yh)) begin
                    $display("BLANK_FAIL active_fork x=%0d/%0d y=%0d/%0d", xz, xh, yz, yh);
                    fail = 1;
                end
                if ((xz >= `H_ACTIVE_W) || (yz >= `V_ACTIVE_W)) begin
                    $display("BLANK_FAIL active_oob x=%0d y=%0d", xz, yz);
                    fail = 1;
                end
            end else begin
                // 驱零核：任何消隐拍横纵都必须为零（四处肩区 + 同步带全覆盖）。
                if ((xz !== 0) || (yz !== 0)) begin
                    $display("BLANK_FAIL zero_core_nonzero x=%0d y=%0d", xz, yz);
                    fail = 1;
                end
                // 粘末核：第二帧的消隐拍不得被清成零，且读数必须是合法窗内坐标。
                if (frame1) begin
                    if ((xh > X_PEAK) || (yh > Y_PEAK)) begin
                        $display("BLANK_FAIL hold_oob x=%0d y=%0d", xh, yh);
                        fail = 1;
                    end
                    if ((xh !== X_PEAK)) begin
                        $display("BLANK_FAIL hold_x_not_last x=%0d y=%0d", xh, yh);
                        fail = 1;
                    end
                end
            end

            // 冷启后首个有效窗之前：粘末寄存器必须随复位为零，不冒锁存痕迹。
            if (!first_active_seen && ((xh !== 0) || (yh !== 0))) begin
                $display("BLANK_FAIL reset_hold_dirty x=%0d y=%0d", xh, yh);
                fail = 1;
            end

            // 四处肩区锚点：全零与粘末相反，粘末值恰为进消隐前最后一格合法坐标。
            if (at_h_back_f1 || at_h_front_f1 || at_v_back || at_v_front) begin
                // 驱零侧锚点全零。
                if (!((xz === 0) && (yz === 0))) begin
                    $display("BLANK_FAIL anchor_not_zero x=%0d y=%0d rows=%0d fall=%0d",
                             xz, yz, active_rows_seen, since_de_fall);
                    fail = 1;
                end
                // 粘末侧：x 恒粘行末 15。
                //  后肩（行后肩/场后肩）发生在新行已开始、该行首个有效格之前，
                //  寄存器仍粘“上一条已完成有效行”的末格，y=rows-2；
                //  首条有效行的后肩之前本帧无有效行，粘冷启零 y=0（不冒锁存痕迹）。
                //  前肩（行前肩/场前肩）粘本行末格 y=rows-1。
                if (at_v_back) begin
                    if (!((xh === X_PEAK) && (yh === 0))) begin
                        $display("BLANK_FAIL vback_anchor_bad_hold x=%0d y=%0d rows=%0d",
                                 xh, yh, active_rows_seen);
                        fail = 1;
                    end
                end else if (at_h_back_f1) begin
                    if (!((xh === X_PEAK) && (yh === (active_rows_seen - 1)))) begin
                        $display("BLANK_FAIL hback_anchor_bad_hold x=%0d y=%0d rows=%0d",
                                 xh, yh, active_rows_seen);
                        fail = 1;
                    end
                end else begin
                    if (!((xh === X_PEAK) && (yh === (active_rows_seen - 1)))) begin
                        $display("BLANK_FAIL front_anchor_bad_hold x=%0d y=%0d rows=%0d",
                                 xh, yh, active_rows_seen);
                        fail = 1;
                    end
                end
                if (at_h_back_f1)  h_back_seen  = h_back_seen + 1;
                if (at_h_front_f1) h_front_seen = h_front_seen + 1;
                if (at_v_back)     v_back_seen  = v_back_seen + 1;
                if (at_v_front)    v_front_seen = v_front_seen + 1;
            end

            // 中途清场核：软复位当拍粘末寄存器必须随光束一同净零，不得残留旧合法点。
            if (mid_fire_m) begin
                mid_fires = mid_fires + 1;
                if ((xm !== 0) || (ym !== 0)) begin
                    $display("BLANK_FAIL mid_wipe_dirty x=%0d y=%0d", xm, ym);
                    fail = 1;
                end
                mid_wipe_checked = 1;
            end
            // 清场之后重新出现有效窗：粘末核必须恢复逐格更新（寄存器未被锁死），
            // 窗内仍是合法零基刻度；软复位使该核光束重新起步，不与未复位核同位，故只自核。
            if (mid_wipe_checked && de_m) begin
                if ((xm >= `H_ACTIVE_W) || (ym >= `V_ACTIVE_W)) begin
                    $display("BLANK_FAIL mid_recover_oob x=%0d y=%0d", xm, ym);
                    fail = 1;
                end
                mid_recovered = 1;
            end
            // 恢复后再次进入消隐带：粘末必须重新粘住新合法点，证明功能完全恢复。
            if (mid_recovered && !de_m && (xm === 0) && (ym === 0)
                && (mid_fires >= 1)) begin
                // 驱零才允许 (0,0)；粘末核恢复后的消隐拍必须带非零合法末点。
                $display("BLANK_FAIL mid_rehold_lost x=%0d y=%0d", xm, ym);
                fail = 1;
            end
        end

        if (active_pairs < (`H_ACTIVE_W * `V_ACTIVE_W * 2)) begin
            $display("BLANK_FAIL active_pairs=%0d", active_pairs);
            fail = 1;
        end
        if (frame_seen < 2) begin
            $display("BLANK_FAIL frames=%0d", frame_seen);
            fail = 1;
        end
        // 第二帧之后允许进入第三帧；锚点只在第二帧窗内计一次，覆盖数须恰好。
        if ((h_back_seen != `V_ACTIVE_W) || (h_front_seen != `V_ACTIVE_W)
            || (v_back_seen != 1) || (v_front_seen != 1)) begin
            $display("BLANK_FAIL anchor_coverage back_h=%0d front_h=%0d back_v=%0d front_v=%0d",
                     h_back_seen, h_front_seen, v_back_seen, v_front_seen);
            fail = 1;
        end
        if (!mid_wipe_checked || (mid_fires < 1)) begin
            $display("BLANK_FAIL mid_fire_missing fires=%0d", mid_fires);
            fail = 1;
        end
        if (!mid_recovered) begin
            $display("BLANK_FAIL mid_recover_missing");
            fail = 1;
        end

        if (fail) begin
            $display("BLANK_FAIL");
            $finish;
        end
        $display("BLANK_PASS anchors(back_h=%0d front_h=%0d back_v=%0d front_v=%0d) active_pairs=%0d frames=%0d mid_fires=%0d",
                 h_back_seen, h_front_seen, v_back_seen, v_front_seen, active_pairs, frame_seen, mid_fires);
        $finish;
    end
endmodule
