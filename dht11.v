`timescale 1ns / 1ps

module dht11 (
    input        clk,
    input        rst,
    input        tmp_hmd,
    output [7:0] humidity,
    output [7:0] temperature,
    output       led_valid,
    inout        dht11
);

    wire w_tick_us;
    wire w_valid;

    tick_gen_us U_TICK_GEN (
        .clk(clk),
        .rst(rst),
        .tick_us(w_tick_us)
    );

    dht11_controller U_DHT11_CNTL (
        .clk(clk),
        .rst(rst),
        .dht11_start(tmp_hmd),
        .tick_us(w_tick_us),
        .humidity(humidity),
        .temperature(temperature),
        .valid(led_valid),
        .dht11(dht11)
    );

endmodule


module dht11_controller (
    input        clk,
    input        rst,
    input        dht11_start,
    input        tick_us,
    output [7:0] humidity,
    output [7:0] temperature,
    output       valid,        // for check sum
    inout        dht11
);

    parameter IDLE = 0, START = 1, WAIT = 2, SYNCH = 3, SYNCL = 4;
    parameter DATA_SYNC = 5, DATA_COUNT = 6, DATA_DECISION = 7;
    parameter STOP = 8;

    reg [3:0] c_state, n_state;
    reg [5:0] bit_cnt_reg, bit_cnt_next;  // receive bit counter
    reg [$clog2(19_000)-1:0]
        tick_cnt_reg, tick_cnt_next;  // geneal tick counter
    reg out_sel_reg, out_sel_next;  // dht11 io 3state control
    reg dht11_reg, dht11_next;  // dht11 output drive

    reg [39:0] data_reg, data_next;



    // dht11 output 3state control
    assign dht11 = (out_sel_reg) ? dht11_reg : 1'bz;

    assign valid = (data_reg[7:0]==(data_reg[39:32] + data_reg[31:24] + data_reg [23:16] + data_reg[15:8])) ? 1:0;

    assign humidity = data_reg[39:32];
    assign temperature = data_reg[23:16];

    //synchronizer
    reg dht11_sync_0, dht11_sync_1;
    wire dht_in_stable;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            dht11_sync_0 <= 1'b1;
            dht11_sync_1 <= 1'b1;
        end else begin
            dht11_sync_0 <= dht11;  // 실제 핀에서 입력 받음
            dht11_sync_1 <= dht11_sync_0;  // 한 번 더 통과시켜 안정화
        end
    end

    assign dht_in_stable = dht11_sync_1;

    always @(posedge clk, posedge rst) begin
        if (rst) begin
            c_state      <= IDLE;
            bit_cnt_reg  <= 0;
            tick_cnt_reg <= 0;
            out_sel_reg  <= 1'b1;  // default output mode 
            dht11_reg    <= 1'b1;  // default high state
            data_reg     <= 0;
        end else begin
            c_state      <= n_state;
            bit_cnt_reg  <= bit_cnt_next;
            tick_cnt_reg <= tick_cnt_next;
            out_sel_reg  <= out_sel_next;
            dht11_reg    <= dht11_next;
            data_reg     <= data_next;
        end
    end

    always @(*) begin
        n_state       = c_state;
        bit_cnt_next  = bit_cnt_reg;
        tick_cnt_next = tick_cnt_reg;
        out_sel_next  = out_sel_reg;
        dht11_next    = dht11_reg;
        data_next     = data_reg;
        case (c_state)
            IDLE: begin
                dht11_next   = 1'b1;
                out_sel_next = 1'b1;
                if (dht11_start) begin
                    bit_cnt_next  = 0;
                    tick_cnt_next = 0;
                    n_state       = START;
                end
            end
            START: begin
                dht11_next = 1'b0;
                if (tick_us) begin
                    if (tick_cnt_reg > 19_000) begin
                        tick_cnt_next = 0;
                        n_state = WAIT;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            WAIT: begin
                dht11_next = 1'b1;
                if (tick_us) begin
                    if (tick_cnt_reg > 30) begin
                        tick_cnt_next = 0;
                        n_state = SYNCL;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            SYNCL: begin
                // output is high impedance "z"
                out_sel_next = 1'b0;
                if (tick_us) begin
                    if ((tick_cnt_reg > 40) && (dht_in_stable)) begin
                        tick_cnt_next = 0;
                        n_state = SYNCH;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            SYNCH: begin
                if (tick_us) begin
                    if ((tick_cnt_reg > 40) && (!dht_in_stable)) begin
                        tick_cnt_next = 0;
                        n_state = DATA_SYNC;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
            DATA_SYNC: begin
                if (tick_us) begin
                    if (dht_in_stable) begin //1. 동기화된 High 신호가 들어오면
                        tick_cnt_next = 0; //2. 이제부터 High 길이르르 재기 위해 카운터 리셋
                        n_state = DATA_COUNT;  //3. 측정 상태로 이동
                    end else begin
                        //4. 타임아웃 : 100us 넘게 Low라면 센서 오류로 간주하고 IDLE로 복귀
                        if (tick_cnt_reg > 100) begin
                            tick_cnt_next = 0;
                            n_state = IDLE;
                        end else begin
                            tick_cnt_next = tick_cnt_reg + 1;
                        end
                    end
                end
            end
            DATA_COUNT: begin
                if (tick_us) begin
                    if (!dht_in_stable) begin  //high 구간 끝남
                        n_state = DATA_DECISION;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1; //high 유지 시간 측정 중
                    end
                end
            end
            DATA_DECISION: begin
                data_next[39-bit_cnt_reg] = (tick_cnt_reg > 40) ? 1'b1 : 1'b0;

                //2. 비트 카운트 확인
                if (bit_cnt_reg == 39) begin
                    tick_cnt_next = 0;
                    n_state = STOP;
                end else begin
                    //3. 아직 받을 비트가 남았다면 다음 비트의 High를 기다리기 위해 DATA_SYNC로 돌아가기
                    bit_cnt_next = bit_cnt_reg + 1;
                    tick_cnt_next = 0;
                    n_state = DATA_SYNC;
                end
            end
            STOP: begin
                if (tick_us) begin
                    if (tick_cnt_reg > 50) begin
                        tick_cnt_next = 0;
                        out_sel_next = 1'b1;
                        n_state = IDLE;
                    end else begin
                        tick_cnt_next = tick_cnt_reg + 1;
                    end
                end
            end
        endcase
    end

endmodule
