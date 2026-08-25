# UART FIFO Sensor System

Verilog HDL로 구현한 FPGA 통합 프로젝트입니다. UART와 FIFO를 통해 PC 명령을 수신하고, Stopwatch/Watch, HC-SR04 초음파 센서, DHT11 온습도 센서를 제어합니다. 선택한 기능의 결과는 7-Segment Display에 표시하고 UART TX를 통해 ASCII 문자열로 전송할 수 있습니다.

## 주요 기능

- 9,600 bps UART 송수신(8 data bit, 1 stop bit)
- 16× oversampling 기반 UART RX/TX
- RX/TX용 64-byte FIFO
- UART ASCII 명령과 FPGA push button 입력 통합
- Stopwatch의 Run/Stop, Clear, Up/Down count
- Watch의 Hour/Minute 설정
- HC-SR04 거리 측정
- DHT11 온도·습도 측정 및 checksum 확인
- 4-digit 7-Segment Display 출력
- 측정값과 시간 정보를 ASCII 형식으로 UART 전송
- UART, 센서 응답 및 통합 기능을 확인하는 테스트벤치

## 시스템 구성

```text
PC UART RX
     ↓
 UART Receiver → RX FIFO → ASCII Decoder
                              ↓
FPGA Buttons ───────────▶ Input Control
                              ↓
       ┌──────────────────────┼──────────────────────┐
       ↓                      ↓                      ↓
Stopwatch / Watch         HC-SR04                 DHT11
       └──────────────────────┼──────────────────────┘
                              ↓
                    FND / ASCII Formatter
                              ↓
                    TX FIFO → UART TX → PC
```

## 프로젝트 구조

| 파일 | 역할 |
|---|---|
| `top_all.v` | UART, FIFO, 시간 기능, 센서와 디스플레이를 연결하는 최상위 모듈 |
| `uart.v` | UART RX/TX 및 baud tick generator |
| `fifo.v` | Parameterized 8-bit synchronous FIFO |
| `ascii_decoder.v` | 수신 ASCII 문자를 내부 버튼 명령으로 변환 |
| `ascii_sender.v` | 시간 및 센서 데이터를 ASCII 문자열로 변환 |
| `top_stopwatch_watch.v` | Stopwatch/Watch 제어장치와 데이터패스 |
| `TOP_sr04_controller.v` | HC-SR04 trigger/echo 제어 및 거리 계산 |
| `dht11.v` | DHT11 단일선 통신과 온습도 데이터 처리 |
| `fnd_controller.v` | 기능별 숫자 선택, 자리 분리 및 FND scanning |
| `BD.v` | FPGA push button debounce |
| `tb_top_all.v` | 전체 시스템 테스트벤치 |

## UART 명령

대문자와 소문자를 모두 인식합니다.

| 키 | 내부 명령 | 용도 |
|---|---|---|
| `R` / `r` | Right | Run/Stop 또는 설정 모드 이동 |
| `L` / `l` | Left | Clear 또는 설정 모드 이동 |
| `U` / `u` | Up | 시간 값 증가 |
| `D` / `d` | Down | Down-count 전환 또는 시간 값 감소 |
| `S` / `s` | Status | 현재 선택 기능의 데이터를 UART로 전송 |
| `M` / `m` | Measure | HC-SR04 거리 측정 시작 |
| `T` / `t` | Temperature/Humidity | DHT11 측정 시작 |

UART에서 수신한 `R/L/U/D` 명령은 보드의 물리 버튼 입력과 합쳐져 동일한 방식으로 동작합니다.

## 스위치 기능 선택

| 조건 | 선택 기능 |
|---|---|
| `sw[3] = 0`, `sw[1] = 0` | Watch |
| `sw[3] = 0`, `sw[1] = 1` | Stopwatch |
| `sw[3] = 1`, `sw[2] = 0` | HC-SR04 거리 |
| `sw[3] = 1`, `sw[2] = 1` | DHT11 온도/습도 |

시간 모드에서 `sw[0]`은 FND에 표시할 자리 그룹을 선택합니다.

## UART 출력 형식

`S` 명령을 입력하면 선택한 기능에 맞는 ASCII 데이터와 단위를 전송합니다.

- 시간: 숫자를 `:`으로 구분
- HC-SR04: 거리 뒤에 `cm` 추가
- DHT11: 습도 뒤에 `%`, 온도 뒤에 `*` 추가

## 개발 환경

- Verilog HDL
- 100 MHz system clock 기준
- AMD Xilinx Vivado 또는 Verilog 지원 HDL simulator
- Basys 3 등 FPGA board
- HC-SR04 ultrasonic sensor
- DHT11 temperature/humidity sensor
- UART terminal(9,600 bps)

## 시뮬레이션

1. 저장소의 모든 `.v` 파일을 simulation project에 추가합니다.
2. `tb_top_all`을 simulation top으로 설정합니다.
3. simulation을 실행해 UART RX 명령, 버튼 입력, HC-SR04 echo와 DHT11 응답을 확인합니다.
4. `tx`, `fnd_data`, `fnd_com`, `led`, `trig`, `dht11` 신호를 관찰합니다.

테스트벤치는 다음 흐름을 포함합니다.

- UART로 Watch 설정 명령 전송
- 물리 버튼과 UART 명령의 통합 동작 확인
- Stopwatch Run/Stop, Down-count, Clear 확인
- HC-SR04 echo pulse를 생성하고 거리 출력 확인
- DHT11 40-bit 응답 데이터 생성
- 센서 결과의 UART ASCII 출력 확인

## FPGA 적용

1. 모든 RTL 파일을 Vivado project에 추가합니다.
2. `top_all`을 synthesis top으로 설정합니다.
3. 사용하는 보드에 맞춰 clock, reset, button, switch, UART, FND, HC-SR04 및 DHT11 핀을 XDC에 연결합니다.
4. Bitstream을 생성하고 FPGA에 programming합니다.
5. PC UART terminal을 9,600 bps로 연결합니다.

## 참고 사항

- 원본 소스에는 XDC 파일이 포함되어 있지 않으므로 보드에 맞는 pin constraint를 별도로 작성해야 합니다.
- Clock divider는 100 MHz 입력 clock을 기준으로 작성되어 있습니다. 다른 clock을 사용할 경우 UART, debounce, sensor timing과 FND divider 값을 조정해야 합니다.
- DHT11은 bidirectional single-wire 신호이므로 FPGA pin의 I/O 설정을 확인해야 합니다.
- 라이선스 파일은 현재 포함되어 있지 않습니다.
