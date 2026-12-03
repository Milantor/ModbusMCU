# STM32 + ESP32: контроллер с выходом в интернет

[![cmake](https://img.shields.io/badge/build-CMake%20%2B%20Ninja-064F8C?logo=cmake&logoColor=white)](https://cmake.org)
[![c++](https://img.shields.io/badge/C%2B%2B-23-00599C?logo=cplusplus&logoColor=white)](https://isocpp.org)
[![stm32](https://img.shields.io/badge/STM32-F103C8T6-03234B?logo=stmicroelectronics&logoColor=white)](https://www.st.com/en/microcontrollers-microprocessors/stm32f103c8.html)
[![esp32](https://img.shields.io/badge/ESP32-WROOM--32-E7352C?logo=espressif&logoColor=white)](https://www.espressif.com/en/products/socs/esp32)
[![license](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)

Устройство из двух плат, разделённое по ответственности: STM32 работает с железом, ESP32 — с сетью. Между собой общаются по UART.

## Что это

**STM32F103C8T6 — логика устройства.** Кнопки, светодиоды, а дальше сервоприводы, шаговые двигатели и датчики. Про WiFi он не знает и знать не должен.

**ESP32 WROOM-32 — сетевой шлюз.** MQTT, HTTP, управление с телефона. Про то, что к нему подключено, знает только в объёме протокола обмена.

Разделение даёт две независимые прошивки: можно менять сетевую часть, не трогая логику устройства, и наоборот. Плюс каждая плата занимается тем, для чего сделана: у STM32 предсказуемые тайминги и нормальная работа с периферией, у ESP32 — стек TCP/IP и WiFi.

```
телефон ──(wifi/mqtt)── ESP32 ──(uart)── STM32 ──(gpio/spi/pwm)── кнопки, светодиоды,
                        шлюз            логика                   приводы, датчики
```

Софт на STM32 — C++ без HAL: периферия настраивается через регистры, из внешнего берётся только CMSIS (адреса регистров, стартовый код, скрипт линковки). Цель — понимать и контролировать каждый байт, который уходит в железо.

## Состояние проекта

| | |
| --- | --- |
| Работает | сборка прошивки STM32 через CMake + Ninja двумя тулчейнами (clang 21 и GCC 9.2.1); драйвер GPIO через регистры; задержка на SysTick без прерываний; линковка по CMSIS-скрипту; прошивка через ST-Link |
| В работе | мигание светодиодом на STM32 (тело `main` дописывается), перенос прошивки на openocd; ESP32 |
| Не начато | UART между платами, протокол обмена, кнопки, приводы, MQTT, OTA |

## Архитектура

Зависимости идут строго в одну сторону:

```
app/     логика устройства: команды, состояния, события
 ↓
bsp/     конфигурация платы: какой пин к чему припаян, частота кварца
 ↓
drv/     драйверы периферии: GPIO, UART, SPI, TIM — здесь уже регистры
 ↓
CMSIS    адреса регистров, стартовый код
```

Номеров пинов в `app/` нет. При переносе на другой МК переписывается `drv/` и `bsp/`, логика остаётся.

## Роадмап

- [ ] **0. Проверка плат: мигание светодиодом**
  - [~] 0.1 STM32, bare-metal
  - [ ] 0.2 ESP32, ESP-IDF
- [ ] **1. Связь между платами**
  - [ ] 1.1 UART TX в обе стороны
  - [ ] 1.2 UART RX на прерываниях, кольцевой буфер
  - [ ] 1.3 Протокол: кадрирование (COBS), CRC16, seq/ack, heartbeat, поведение при потере связи
  - [ ] 1.4 Прикладной уровень: состояния кнопок STM32 → светодиоды, команды с ESP32 → выходы STM32
- [ ] **2. Периферия и сеть**
  - [ ] сервоприводы и шаговые двигатели (ШИМ, разгон)
  - [ ] датчик на SPI (оптический сенсор от мыши)
  - [ ] MQTT, управление с телефона, веб-страница на ESP32
  - [ ] обновление прошивки STM32 через ESP32

## Сборка

Нужны CMake, ninja и ST-Link. Тулчейны, CMSIS и линкерный скрипт берутся из пакетов
PlatformIO, которые уже лежат в `~/.platformio/packages` — ничего скачивать не нужно.

```bash
# основная сборка: clang 21, C++23
cmake -S stm32 -B stm32/build -G Ninja \
      -DCMAKE_MAKE_PROGRAM=$HOME/.platformio/packages/tool-ninja/ninja \
      -DCMAKE_TOOLCHAIN_FILE=$PWD/stm32/cmake/arm-clang.cmake
cmake --build stm32/build

# запасная сборка: GCC 9.2.1, gnu++2a
cmake -S stm32 -B stm32/build-gcc -G Ninja \
      -DCMAKE_MAKE_PROGRAM=$HOME/.platformio/packages/tool-ninja/ninja \
      -DCMAKE_TOOLCHAIN_FILE=$PWD/stm32/cmake/arm-gcc.cmake
cmake --build stm32/build-gcc

cmake --build stm32/build --target size   # карта и размеры секций
```

Результат — `stm32/build/firmware.elf`, `firmware.bin`, `firmware.map`. Рядом генерируется
`compile_commands.json`, по нему работает clangd.

Прошивка: цель `flash` через openocd появится отдельным пунктом. До этого прошиваем
через PlatformIO, который пока остаётся в репозитории:

```bash
cd stm32
pio run -e bluepill_clang -t upload
```

Пути к пакетам собраны в `stm32/cmake/pio-packages.cmake`; флаги и листинг исходников —
в `stm32/CMakeLists.txt`, toolchain-специфичное — в `stm32/cmake/arm-clang.cmake`
и `stm32/cmake/arm-gcc.cmake`.

Особенности окружения, о которые легко споткнуться:

- CMake-сборка использует **GCC 9.2.1** из пакета `toolchain-gccarmnoneeabi` целиком
  (компиляторы, newlib, libstdc++), поэтому стандарт там `gnu++2a`: `c++20` GCC 9 не понимает;
- clang 21 компилирует в режиме C++23, но стандартная библиотека — libstdc++ 9.2.1:
  `<span>`, `<expected>`, `<format>` и `<ranges>` недоступны;
- `-ffreestanding` не делает `main` точкой входа: имя манглится, поэтому в `main.cpp`
  стоит `extern "C" int main()`;
- путь к toolchain-файлу передаётся **абсолютным**: относительный CMake резолвит от каталога
  сборки, а не от исходников;
- ST-Link из комплекта — клон; если прошивка не проходит, помогает зажать `NRST`, запустить
  upload и отпустить;
- `bluepill_f103c8` объявляет 64 KB флеша, у многих клонов реально 128 KB.

## Подключение

| Что | STM32F103C8T6 | ESP32 WROOM-32 |
| --- | --- | --- |
| UART TX | `PA9` | `GPIO17` |
| UART RX | `PA10` | `GPIO16` |
| Светодиод | `PB12` | `GPIO4` |
| Кнопки | `PB0`, `PB1` | — |
| Отладка | `PA13` / `PA14` (SWD) | UART0 через USB |

Схема включения светодиода: пин → резистор 220–330 Ом → светодиод → GND.

По питанию: обе платы от 5 В, каждая через свой стабилизатор. ESP32 на старте WiFi потребляет до 500 мА, питать её от пина 3.3 В STM32 нельзя. Земля общая — без неё UART не работает.

## Документация

`ARCHITECTURE.md` — появится вместе с протоколом: формат кадров, обработка ошибок, диаграмма состояний.

## Лицензия

AGPL-3.0, полный текст в [LICENSE](LICENSE).
