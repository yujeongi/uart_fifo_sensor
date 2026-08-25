`timescale 1ns / 1ps

module tb_top_all ();

    reg clk, rst, btnR, btnL, btnU, btnD, rx, echo;
    reg [3:0] sw;
    //0000: sw, msec_sec

    wire trig, tx;
    wire [4:0] led;
    wire [3:0] fnd_com;
    wire [7:0] fnd_data;
    wire dht11;



    reg dht_sensor_data;
    reg io_oe;
    wire [7:0] humidity, temperature;
    //wire [5:0] led;
    wire valid;
    //wire dht11; //inout이라서 reg가 아니라 wire 타입을 사용해야 함

    //  tb io mode 변환.
    assign dht11 = (io_oe) ? dht_sensor_data : 1'bz; //센서 입장에서 io 제어
    // 1/9600 = 약 104,167 ns
    parameter BIT_PERIOD = 104167;
    parameter B_period = 104167 * 18;
    parameter US_DELAY = 1000, MS_DELAY = 1_000_000;

    parameter [7:0] HUMI_INT = 8'd19;  // 습도 정수부
    parameter [7:0] TEMP_INT = 8'd26;  // 온도 정수부
    parameter [39:0] DATA_STREAM = {
        HUMI_INT, 8'h00, TEMP_INT, 8'h00, HUMI_INT + TEMP_INT
    };



    top_all dut (
        .clk     (clk),
        .rst     (rst),
        .btnR    (btnR),
        .btnL    (btnL),
        .btnU    (btnU),
        .btnD    (btnD),
        .rx      (rx),
        .sw      (sw),
        .echo    (echo),      //sr04
        .trig    (trig),      //sr04
        .dht11   (dht11),     //dht11 sensor pin
        .led     (led),
        .fnd_com (fnd_com),
        .fnd_data(fnd_data),
        .tx      (tx)
    );

    always #5 clk = ~clk;

    task uart_send(input [7:0] data);
        integer i;
        begin
            rx = 0;  //start bit
            #(BIT_PERIOD);
            for (i = 0; i < 8; i = i + 1) begin
                rx = data[i];
                #(BIT_PERIOD);
            end
            rx = 1;  //stopbit
            #(BIT_PERIOD);
        end
    endtask
    integer i = 0;
    initial begin
        //초기화
        clk  = 0;
        rst  = 1;
        btnR = 0;
        btnL = 0;
        btnU = 0;
        btnD = 0;
        rx   = 1;  //uart idle상태는 high
        sw   = 4'b0000;  //stopwatch
        echo = 0;

        #100;
        rst = 0;
        #200;

        // 1. 키보드 r 입력, watch set up 모드 진입
        // r ascii: 8'h72
        uart_send(8'h72);
        #(B_period);

        // 2. watch display 전환 + led[0] 확인
        sw   = 4'b0001;

        // 3. btnU 1번, keyU 1번
        btnU = 1;
        #80_000;
        uart_send(8'h55);
        #(B_period);

        // 4. btnR 입력 min 점멸
        btnR = 1;
        #80_000;
        // 5. btn D, key D 한번씩
        btnD = 1;
        #80_000;
        uart_send(8'h44);
        #(B_period);

        // 6. btnL, keyL 한번
        btnL = 1;
        #80_000;
        uart_send(8'h4C);
        #(B_period);

        // 7. sw[1] = 1, keyR 입력, led[1] on
        sw = 4'b0010;
        uart_send(8'h52);
        #(B_period);

        // 8. keyR 입력 (정지확인)
        uart_send(8'h52);
        #(B_period);

        //9. keyD 입력, btnR 입력 (down count)
        uart_send(8'h44);
        #(B_period);
        btnR = 1;
        #80_000;

        //10. btnR 입력(정지)
        btnR = 1;
        #80_000;

        // 11.keyL 입력
        uart_send(8'h4C);
        #(B_period);

        // 12. sw[3] = 1
        sw = 4'b1000;
        // 13. keyM 입력해서 sr04 start
        uart_send(8'h4D);
        #(B_period);

        #(US_DELAY * 200);
        //echo response
        //@(negedge trig);
        echo = 1;
        #(MS_DELAY);
        echo = 0;

        #(MS_DELAY);
        // 14 fnd 확인
        // 15 keyS 입력 17cm tx로 나가는 거 확인
        uart_send(8'h53);
        #(B_period);
        #(B_period);

        // 16. sw[3:2] = 2'b11
        sw = 4'b1100;
        // 17. keyT 입력
        uart_send(8'h54);
        #(B_period);

        io_oe = 0;
        wait (!dht11);
        // 18msec 대기
        wait (dht11);
        #30000;
        // 입력 모드로 변환
        io_oe = 1;
        dht_sensor_data = 1'b0;
        #80000;
        dht_sensor_data = 1'b1;
        #80000;
        for (i = 39; i >= 0; i = i - 1) begin
            dht_sensor_data = 0;
            #50000;
            dht_sensor_data = 1'b1;
            #(DATA_STREAM[i] ? 70000 : 26000);

        end
        dht_sensor_data = 0;
        #50000;
        io_oe = 0;  //io_enable을 센서 쪽에서 끊기
        #50000;

        // 19 keyS 입력 196 26* tx로 나가는 거 확인
        uart_send(8'h53);
        #(B_period);
        $stop;
    end

endmodule
