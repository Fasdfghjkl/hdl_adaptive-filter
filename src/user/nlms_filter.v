module nlms_filter #(
    parameter TAPS = 625,             // 滤波器阶数 L
    parameter DATA_WIDTH = 16,       // 输入数据位宽 (Q15)
    parameter WEIGHT_WIDTH = 32,     // 权重数据位宽 (Q31高精度)
    parameter MU_UPDATE_CNT = 900
)(
    input  wire clk,
    input  wire rst_n,
    
    input  in_update,
    // 数据流接口
    input  wire valid_in,            // 采样时钟使能 (例如 16kHz 的脉冲)
    input  wire signed [DATA_WIDTH-1:0] d_in, // Primary Input (混合信号 a+b')
    input  wire signed [DATA_WIDTH-1:0] x_in, // Reference Input (参考干扰 b)
    
    output reg  valid_out,           // 输出有效信号
    output reg  signed [DATA_WIDTH-1:0] e_out // Error Output (提取出的纯净信号 a)
);

// ==========================================
// 1. 内部寄存器与连线定义
// ==========================================
// 状态机定义
localparam IDLE         = 3'd0;
localparam SHIFT_DATA   = 3'd1; // 移位更新 x[n] 历史数据
localparam CALC_FIR     = 3'd2; // 计算 y = w^T * x
localparam CALC_NORM    = 3'd3; // 计算能量及除法 mu/(x^2 + eps)
localparam UPDATE_W     = 3'd4; // 更新权重 w = w + delta_w

reg [2:0] state;
reg [2:0] state_dy;
reg [2:0] next_state;
reg [9:0] tap_cnt;              // 抽头计数器 (0~1023)
reg [9:0] tap_cnt_d1;

// 数据RAM与权重RAM
reg [9:0] fir_rd_ptr;
wire [9:0] x_rd_ptr;
reg [9:0] x_wr_ptr;
wire signed [15:0] x_bram_dout;
// wire signed [15:0] valid_x_old;
wire signed [31:0] w_old;
wire signed [31:0] w_new_raw;
reg signed [31:0] w_new_sat; // 饱和截断后的权重
wire signed [31:0] w_bram_din;
wire signed [31:0] w_bram_dout;
wire x_bram_we;
reg w_we_pipe;
reg [9:0] w_addr_pipe;
reg buffer_full;

// 运算过程寄存器
reg mac_en;
reg signed [47:0] mac_acc;      // 乘加累加器 (48bit防溢出)
wire signed [47:0] current_mac_val;
reg signed [DATA_WIDTH-1:0] y_out;
reg signed [DATA_WIDTH-1:0] error_reg;

// mul
reg signed [47:0] x_power; // 全局能量寄存器，不再需要每次清零
wire signed [31:0] x_power_q15;
localparam EPSILON = 32'd100; // 正则化常数
wire signed [31:0] ext_x_in;
// wire signed [31:0] ext_x_old;
wire signed [31:0] x_new_sq; // Q15 * Q15 = Q30
// wire signed [31:0] x_old_sq;
wire signed [31:0] ext_err;
wire signed [31:0] ext_x_tap;
wire signed [47:0] e_mul_x_out;
wire signed [31:0] e_mul_x;
wire signed [47:0] delta_w_full_out;
wire signed [47:0] delta_w_full;
wire signed [31:0] delta_w;
wire signed [47:0] mac_acc_added;

// 除法器相关信号 (需要外部例化除法IP)
reg signed [47:0] mu_numerator;
reg signed [31:0] x_power_divisor;
reg div_start;
reg div_processing;
reg [4:0] div_cnt;
reg div_done;
wire signed [WEIGHT_WIDTH-1:0] mu_norm; // 归一化后的步长

// ==========================================
// 自动步长重置 (VSS Trigger) 信号定义
// ==========================================
wire signed [31:0] e_sq;          // 误差的平方
reg [47:0] p_short;               // 短期能量累加器
reg [47:0] p_long;                // 长期能量累加器
reg [15:0] cooldown_cnt;          // 冷却倒计时，防止连续频繁触发
reg auto_update;                  // 内部生成的自动重置信号

// dynamic mu
reg [15:0] dmu_counter;
reg [31:0] dynamic_mu;

// 计算当前误差能量 (Q15 * Q15 >> 15 = Q15 格式保留)
// 使用绝对值或平方均可，平方对突变更敏感
assign e_sq = (ext_err * ext_err) >>> 15;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        p_short <= 0;
        p_long <= 0;
        cooldown_cnt <= 0;
        auto_update <= 1'b0;
    end 
    else if (valid_out) begin
        // 2. 更新短期能量 (时间常数 K=5，约等效于 32 点移动平均)
        // 硬件 EMA 公式: Y = Y - (Y >> K) + X
        p_short <= p_short - (p_short >> 5) + e_sq;
        
        // 3. 更新长期能量 (时间常数 K=10，约等效于 1024 点移动平均)
        p_long  <= p_long  - (p_long  >> 10) + e_sq;

        // 4. 异常检测与冷却逻辑: 比较真实的平均值：(p_short >> 5) 与 (p_long >> 10)
        // 触发条件：短期平均能量 > 长期平均能量的 4 倍 (左移 2 位代表乘以 4)
        if ( ((p_short >> 5) > ((p_long >> 10) << 4)) && 
             (cooldown_cnt == 0) && 
             (p_long > 48'd1000) ) // 增加一个极小值门限，防止系统刚启动时除以/对比 0 导致误触发
        begin
            auto_update <= 1'b1;
            // 触发后进入冷却期，冷却时间略大于大步长+中步长的恢复时间
            cooldown_cnt <= MU_UPDATE_CNT * 2; 
        end 
        else begin
            auto_update <= 1'b0;
            if (cooldown_cnt > 0) begin
                cooldown_cnt <= cooldown_cnt - 1;
            end
        end
    end
    else begin
        auto_update <= 1'b0; // 仅在 valid_out 的那一拍产生高电平脉冲
    end
end

// dynamic mu
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        dmu_counter <= 0;
        dynamic_mu <= 32'h1999999A;
    end
    else if(in_update == 1'b1 || auto_update == 1'b1) begin
        dmu_counter <= 0;
        dynamic_mu <= 32'h1999999A;
    end
    else if(valid_in == 1'b1) begin
        if (dmu_counter < MU_UPDATE_CNT - 1) begin
            dmu_counter <= dmu_counter + 1;
            dynamic_mu <= 32'h1999999A; // 保持 0.2
        end
        else if (dmu_counter < MU_UPDATE_CNT * 2 - 1) begin
            dmu_counter <= dmu_counter + 1;
            dynamic_mu <= 32'h1EB851F; // 保持 0.02
        end
        else begin
            dynamic_mu <= 32'h20C49C;  // 0.001
        end
    end
end

// ==========================================
// 2. FSM 状态跳转控制 (三段式状态机)
// ==========================================
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) state <= IDLE;
    else        state <= next_state;
end

always @(*) begin
    next_state = state;
    case (state)
        IDLE: 
            if (valid_in) next_state = SHIFT_DATA;
        SHIFT_DATA: 
            next_state = CALC_FIR;
        CALC_FIR: 
            if (tap_cnt_d1 == TAPS - 1) next_state = CALC_NORM;
        CALC_NORM: 
            if (div_done) next_state = UPDATE_W; 
        UPDATE_W: 
            if (tap_cnt == TAPS - 1) next_state = IDLE;
        default: next_state = IDLE;
    endcase
end

// mul
assign x_power_q15 = x_power[46:15]; // 将能量降维回到 Q15
assign ext_x_in  = {{16{x_in[15]}}, x_in};
// assign valid_x_old = (buffer_full == 1'b1) ? x_bram_dout : 16'd0;
// assign ext_x_old = {{16{valid_x_old[15]}}, valid_x_old};
assign ext_err = {{16{error_reg[15]}}, error_reg};
assign ext_x_tap = {{16{x_bram_dout[15]}}, x_bram_dout};
assign e_mul_x = e_mul_x_out >>> 15;
// assign delta_w_full = delta_w_full_out >>> 8;
assign delta_w_full = (delta_w_full_out + 48'sd128) >>> 8;
assign delta_w = delta_w_full[31:0];

always @(*) begin
    if (w_old[31] == 1'b0 && delta_w[31] == 1'b0 && w_new_raw[31] == 1'b1) begin
        w_new_sat = 32'h7FFFFFFF; // 钳位在最大正数
    end
    else if (w_old[31] == 1'b1 && delta_w[31] == 1'b1 && w_new_raw[31] == 1'b0) begin
        w_new_sat = 32'h80000000; // 钳位在最大负数
    end
    else begin
        w_new_sat = w_new_raw;    // 正常情况
    end
end

assign w_old = w_bram_dout;
assign w_new_raw = w_old + delta_w;
// assign w_bram_din = w_bram_dout + delta_w;
assign w_bram_din = w_new_sat;

// ==========================================
// 3. 数据流与运算逻辑执行
// ==========================================
always @(*) begin
    // FIR 计算时的地址回溯逻辑
    // 注意：此时 x_wr_ptr 已经加 1，最新数据在 x_wr_ptr - 1 的位置
    if (x_wr_ptr > tap_cnt)
        fir_rd_ptr = x_wr_ptr - 1 - tap_cnt;
    else
        fir_rd_ptr = x_wr_ptr + TAPS - 1 - tap_cnt;
end
// 根据状态选择读地址
assign x_rd_ptr = (state == IDLE) ? x_wr_ptr : fir_rd_ptr;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) mac_en <= 1'b0;
    else mac_en <= (state == CALC_FIR); // 对齐BRAM输出
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        mac_acc <= 0;
    end else if (state == IDLE) begin
        mac_acc <= 0;
    end else if (mac_en) begin
        mac_acc <= current_mac_val;
    end
end

assign current_mac_val = mac_acc + mac_acc_added;

always @(posedge clk or negedge rst_n) begin
    if(rst_n == 1'b0) begin
        state_dy <= 'b0;
    end
    else begin
        state_dy <= state;
    end
end

always @(posedge clk or negedge rst_n) begin
    if(rst_n == 1'b0) begin
        y_out <= 'b0;
    end
    else if(tap_cnt_d1 == (TAPS - 1) && state_dy == CALC_FIR) begin
        y_out <= current_mac_val[46:31]; 
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        w_we_pipe <= 1'b0;
        w_addr_pipe <= 10'd0;
    end else begin
        // 当状态为 UPDATE_W 时，发出读请求。
        // 下一拍执行写入
        w_we_pipe <= (state == UPDATE_W); 
        w_addr_pipe <= tap_cnt; 
    end
end

assign x_bram_we = (state == SHIFT_DATA);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        x_wr_ptr <= 0;
        tap_cnt_d1 <= 0;
        tap_cnt <= 0;
        error_reg <= 0;
        valid_out <= 0;
        x_power <= 0;
        div_start <= 0;
        buffer_full <= 0;
    end else begin
        tap_cnt_d1 <= tap_cnt;
        
        case (state)
            IDLE: begin
                tap_cnt <= 0;
            end
            
            SHIFT_DATA: begin
                // 将新数据推入移位寄存器最前端 (x[0]是最新数据)
                if (x_wr_ptr == TAPS - 1) begin
                    x_wr_ptr <= 10'b0;
                    buffer_full <= 1'b1;
                end
                else begin
                    x_wr_ptr <= x_wr_ptr + 1'b1;
                end

                // 加上新来的 x_in 的平方，减去马上要被丢弃的平方
                // x_power <= x_power + x_new_sq - x_old_sq;
                x_power <= x_power - (x_power >> 9) + x_new_sq;
            end
            
            CALC_FIR: begin
                // y: Q15 * Q31 = Q46，截取所需位宽
                if(tap_cnt < TAPS - 1) begin
                    tap_cnt <= tap_cnt + 1;
                end
                else begin
                    tap_cnt <= 0;
                end
            end
            
            CALC_NORM: begin
                // 计算误差 e(n) = d(n) - y(n)
                error_reg <= d_in - y_out;
                
                // 启动除法器计算 mu / (X_power + eps)
                if (tap_cnt == 1) begin
                    div_start <= 1'b1;
                    tap_cnt <= 0; // 防止重复触发
                end
                else begin
                    div_start <= 1'b0;
                end
                
                if (div_done) begin
                    // 输出有效的误差信号 a
                    e_out <= error_reg; 
                    valid_out <= 1'b1;
                end
            end
            
            UPDATE_W: begin
                valid_out <= 1'b0;

                if(tap_cnt < TAPS - 1) begin
                    tap_cnt <= tap_cnt + 1;
                end
                else begin
                    tap_cnt <= 0;
                end
            end
        endcase
    end
end

// mult
assign x_new_sq = ext_x_in * ext_x_in;
// assign x_old_sq = ext_x_old * ext_x_old;
assign e_mul_x_out = ext_err * ext_x_tap;
assign delta_w_full_out = mu_norm * e_mul_x;
assign mac_acc_added = ext_x_tap * w_bram_dout;

// ==========================================
// 4. 除法器相关信号
// ==========================================
always @(posedge clk or negedge rst_n) begin
    if(rst_n == 1'b0) begin
        div_processing <= 1'b0;
        div_done <= 1'b0;
        mu_numerator <= 48'b0;
        x_power_divisor <= 32'b0;
    end
    else if(div_start == 1'b1) begin
        mu_numerator <= {16'd0, dynamic_mu} << 8;
        x_power_divisor <= x_power_q15 + EPSILON;
        div_processing <= 1'b1;
    end
    else if(div_cnt == 5'd31) begin
        div_processing <= 1'b0;
        div_done <= 1'b1;
    end
    else begin
        div_done <= 1'b0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if(rst_n == 1'b0) begin
        div_cnt <= 5'b0;
    end
    else if(div_processing == 1'b1) begin
        div_cnt <= div_cnt + 1'b1;
    end
    else begin
        div_cnt <= 5'b0;
    end
end

// div
integer_division integer_division_inst0 (
	.clk(clk), //input clk
	.rstn(rst_n), //input rstn

	.dividend(mu_numerator), //input [47:0] dividend
	.divisor(x_power_divisor), //input [31:0] divisor
	.quotient(mu_norm) //output [47:0] quotient
);

// mult
// integer_multiplier integer_multiplier_inst0 (
// 	.clk(clk), //input clk
// 	.rstn(rst_n), //input rstn

// 	.mul_a(ext_x_in), //input [31:0] mul_a
// 	.mul_b(ext_x_in), //input [31:0] mul_b

// 	.product(x_new_sq) //output [63:0] product
// );

// integer_multiplier integer_multiplier_inst1 (
// 	.clk(clk), //input clk
// 	.rstn(rst_n), //input rstn

// 	.mul_a(ext_x_old), //input [31:0] mul_a
// 	.mul_b(ext_x_old), //input [31:0] mul_b

// 	.product(x_old_sq) //output [63:0] product
// );

// integer_multiplier integer_multiplier_inst2 (
// 	.clk(clk), //input clk
// 	.rstn(rst_n), //input rstn

// 	.mul_a(ext_err), //input [31:0] mul_a
// 	.mul_b(ext_x_tap), //input [31:0] mul_b

// 	.product(e_mul_x_out) //output [63:0] product
// );

// integer_multiplier integer_multiplier_inst3 (
// 	.clk(clk), //input clk
// 	.rstn(rst_n), //input rstn

// 	.mul_a(mu_norm), //input [31:0] mul_a
// 	.mul_b(e_mul_x), //input [31:0] mul_b

// 	.product(delta_w_full_out) //output [63:0] product
// );

// integer_multiplier integer_multiplier_inst4 (
// 	.clk(clk), //input clk
// 	.rstn(rst_n), //input rstn

// 	.mul_a(ext_x_tap), //input [31:0] mul_a
// 	.mul_b(w_bram_dout), //input [31:0] mul_b

// 	.product(mac_acc_added) //output [63:0] product
// );

// bram
bram_sdp bram_sdp_inst0 (
    .dout(x_bram_dout), //output [31:0] dout

    .clka(clk), //input clka
    .cea(x_bram_we), //input cea
    .clkb(clk), //input clkb
    .ceb(rst_n), //input ceb
    .oce(rst_n), //input oce
    .reset(~rst_n), //input reset

    .ada(x_wr_ptr), //input [9:0] ada
    .din({16'b0, x_in}), //input [31:0] din
    .adb(x_rd_ptr) //input [9:0] adb
);

bram_sdp bram_sdp_inst1 (
    .dout(w_bram_dout), //output [31:0] dout

    .clka(clk), //input clka
    .cea(w_we_pipe), //input cea
    .clkb(clk), //input clkb
    .ceb(rst_n), //input ceb
    .oce(rst_n), //input oce
    .reset(~rst_n), //input reset

    .ada(w_addr_pipe), //input [9:0] ada
    .din(w_bram_din), //input [31:0] din
    .adb(tap_cnt) //input [9:0] adb
);

endmodule
