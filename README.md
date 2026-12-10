# STM32 + ESP32: контроллер с выходом в интернет

[![cmake](https://img.shields.io/badge/build-CMake%20%2B%20Ninja-064F8C?logo=cmake&logoColor=white)](https://cmake.org)
[![c++](https://img.shields.io/badge/C%2B%2B-23-00599C?logo=cplusplus&logoColor=white)](https://isocpp.org)
[![stm32](https://img.shields.io/badge/STM32-F103C8T6-03234B?logo=stmicroelectronics&logoColor=white)](https://www.st.com/en/microcontrollers-microprocessors/stm32f103c8.html)
[![esp32](https://img.shields.io/badge/ESP32-WROOM--32-E7352C?logo=espressif&logoColor=white)](https://www.espressif.com/en/products/socs/esp32)
[![license](https://img.shields.io/badge/license-AGPL--3.0-blue)](LICENSE)
[![ci](https://github.com/Milantor/ModbusMCU/actions/workflows/ci.yml/badge.svg)](https://github.com/Milantor/ModbusMCU/actions/workflows/ci.yml)

Устройство из двух плат, разделённое по ответственности: STM32 работает с железом, ESP32 — с сетью. Между собой общаются по витой паре: RS-485, протокол Modbus RTU, ESP32 — master, STM32 — slave.

## Что это

**STM32F103C8T6 — логика устройства.** Кнопки, светодиоды, а дальше сервоприводы, шаговые двигатели и датчики. Про WiFi он не знает и знать не должен.

**ESP32 WROOM-32 — сетевой шлюз.** MQTT, HTTP, управление с телефона. Про то, что к нему подключено, знает только в объёме протокола обмена.

Разделение даёт две независимые прошивки: можно менять сетевую часть, не трогая логику устройства, и наоборот. Плюс каждая плата занимается тем, для чего сделана: у STM32 предсказуемые тайминги и нормальная работа с периферией, у ESP32 — стек TCP/IP и WiFi.

```
телефон ──(wifi/mqtt)── ESP32 ──(rs-485/modbus)── STM32 ──(gpio/spi/pwm)── кнопки,
                        шлюз        витая пара      логика                 приводы, датчики
```

Софт на STM32 — C++ без HAL: периферия настраивается через регистры, из внешнего берётся только CMSIS (адреса регистров, стартовый код) и свой линкерный скрипт. Цель — понимать и контролировать каждый байт, который уходит в железо.

## Состояние проекта

| | |
| --- | --- |
| Работает | сборка прошивки STM32 через CMake + Ninja двумя тулчейнами (clang 21 и GCC 15), без PlatformIO: компилятор — официальный Arm GNU Toolchain, CMSIS — git-сабмодули, линкерный скрипт свой; драйвер GPIO через регистры; задержка на SysTick без прерываний; прошивка целью `flash` через openocd + ST-Link; PB12 мигает 0.5/0.5. ESP32 на ESP-IDF v5.5.6: сборка пресетом `esp32`, прошивка целью `flash` через esptool, GPIO4 мигает 0.5/0.5 |
| В работе | RS-485 и Modbus RTU: шаг 1.1 — PHY (`USART1` + `DE` на GPIO, снятие `DE` по `TC`) |
| Не начато | карта регистров Modbus, кнопки, приводы, MQTT, OTA |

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

- [x] **0. Проверка плат и сборки**
  - [x] 0.1 STM32, bare-metal: PB12 мигает 0.5/0.5, прошивка через цель `flash`
  - [x] 0.2 ESP32, ESP-IDF v5.5.6 напрямую (не через PlatformIO): сборка пресетом, прошивка целью `flash`, GPIO4 мигает 0.5/0.5
  - [x] 0.3 Уход от PlatformIO: тулчейн из официального tarball ARM, CMSIS сабмодулями, свой линкерный скрипт, `CMakePresets.json`
  - [x] 0.4 CI в GitHub Actions: сборка обеих конфигураций, `clang-format` и `clang-tidy` как гейты (проверен намеренной поломкой)
- [ ] **1. Связь ESP32 (master) ↔ STM32 (slave): RS-485, Modbus RTU**
  - [ ] 1.1 RS-485 PHY: `USART1` + `DE` на GPIO, снятие `DE` по флагу `TC`
  - [ ] 1.2 Приём на прерываниях, кольцевой буфер, таймер `t3.5`
  - [ ] 1.3 `proto/`: CRC-16, сборка и разбор кадра, коды исключений, хост-тесты
  - [ ] 1.4 STM32 slave: карта регистров для кнопок и светодиодов
  - [ ] 1.5 ESP32 master: опрос по очереди, таймауты, повтор
  - [ ] 1.6 Два дополнительных STM32 на той же шине (адреса 2, 3)
- [ ] **2. Периферия и сеть**
  - [ ] сервоприводы и шаговые двигатели (ШИМ, разгон)
  - [ ] датчик на SPI (оптический сенсор от мыши)
  - [ ] MQTT, управление с телефона, веб-страница на ESP32
  - [ ] обновление прошивки STM32 через ESP32

## Сборка

Нужны: CMake ≥ 3.25, ninja, clang 21 (основная конфигурация), Arm GNU Toolchain
(AArch32 bare-metal target) и openocd со драйвером `st-link`. Запасная конфигурация
`stm32-gcc` собирает тем же Arm-тулчейном и от clang не зависит. Пакеты PlatformIO
больше не используются.

```bash
# пакеты дистрибутива
apt install ninja-build openocd clang-21
apt install clang-format-21 clang-tidy-21   # проверки стиля и статического анализа

# Arm GNU Toolchain: скачать с developer.arm.com, распаковать в ~/opt,
# затем добавить bin/ в PATH (или задавать ARM_TOOLCHAIN_ROOT при конфигурировании)
export ARM_TOOLCHAIN_ROOT=$HOME/opt/arm-gnu-toolchain-15.3.rel2-x86_64-arm-none-eabi
export PATH=$ARM_TOOLCHAIN_ROOT/bin:$PATH
```

`ARM_TOOLCHAIN_ROOT` нужен не только сборке: из него же `launch.json` берёт путь к gdb.
Путь к самому clang по умолчанию `/usr/bin/clang-21`; другой задаётся при
конфигурировании через `-DCLANG=/path/to/clang-21 -DCLANGXX=/path/to/clang++-21`.

Сабмодули CMSIS (`third_party/cmsis`, `third_party/cmsis_device_f1`) подтягивает сам CMake
при первом конфигурировании; вручную нужно только `git clone --recursive` или
`git submodule update --init --recursive`, если сети при конфигурировании нет.

```bash
cd stm32

cmake --preset stm32-clang          # основная: clang 21, C++23
cmake --build --preset stm32-clang

cmake --preset stm32-gcc            # запасная: GCC 15, тот же C++23
cmake --build --preset stm32-gcc

cmake --build build --target size       # карта и размеры секций, clang-сборка
cmake --build build-gcc --target size   # то же для gcc-сборки
```

Результат — `stm32/build/firmware.elf`, `firmware.bin`, `firmware.map`. Рядом генерируется
`compile_commands.json`, по нему работает clangd.

Прошивка (нужен ST-Link):

```bash
cmake --build --preset flash        # или flash-gcc для gcc-сборки
```

ESP32 (нужен USB-UART; модуль появляется как `/dev/ttyUSB0`):

```bash
cd esp32
export ESPPORT=/dev/ttyUSB0
cmake --preset esp32                             # первый запуск скачивает ESP-IDF и тулчейны
cmake --build --preset esp32                     # сборка
cmake --build --preset esp32 --target flash      # прошивка
cmake --build --preset esp32 --target monitor    # лог, выход — Ctrl+]
```

Ставить ESP-IDF руками не нужно: клон `third_party/esp-idf`, `install.sh esp32` и экспорт
окружения делает configure-шаг (`esp32/cmake/idf-bootstrap.cmake`). Первый конфиг качает
~4.3 ГБ и занимает несколько минут, дальше всё из кеша. Порт и скорость прошивки задаются
**переменными окружения** `ESPPORT` и `ESPBAUD`; `-DESPPORT=...` не работает, потому что
esptool запускается из `cmake -P`-скрипта в момент прошивки и кеша не видит. Запасной
путь — `. ../third_party/esp-idf/export.sh && idf.py -p /dev/ttyUSB0 flash monitor`.

Особенности окружения, о которые легко споткнуться:

- компилятор ищется в `PATH`; `ARM_TOOLCHAIN_ROOT` нужен, только если его там нет.
  sysroot, `libgcc`, `libc_nano` и каталог `libstdc++` вычисляются запросами к самому
  компилятору, версия тулчейна в CMake не зашита;
- clang 21 компилирует в режиме C++23, стандартная библиотека — libstdc++ 15 из того же
  тулчейна;
- `-ffreestanding` не делает `main` точкой входа: имя манглится, поэтому в `main.cpp`
  стоит `extern "C" int main()`;
- при передаче toolchain-файла вручную путь должен быть **абсолютным**: относительный CMake
  резолвит от каталога сборки, а не от исходников (пресеты это уже учитывают);
- ST-Link из комплекта — клон; если прошивка не проходит, помогает зажать `NRST`, запустить
  `flash` и отпустить;
- `bluepill_f103c8` объявляет 64 KB флеша, у многих клонов реально 128 KB;
- стиль и статический анализ проверяются машиной: `stm32/.clang-format` и `stm32/.clang-tidy`.
  Из каталога `stm32/`: `clang-tidy -p build src/drv/f1/gpio.cpp`; из корня репозитория —
  `clang-tidy -p stm32/build stm32/src/drv/f1/gpio.cpp`;
- ESP32: `esp32/sdkconfig` генерируется и в git не входит. Если правишь
  `esp32/sdkconfig.defaults`, старый `sdkconfig` надо удалить — Kconfig к существующему
  файлу дефолты не применяет, и правка молча не доезжает;
- ESP32: флеш на модуле 4 МБ, а дефолт IDF — 2 МБ. В `sdkconfig.defaults` стоит
  `CONFIG_ESPTOOLPY_FLASHSIZE_4MB`, без него верхние два мегабайта недоступны партициям;
- ESP32: штатный светодиод девкита сидит на `GPIO2`, поэтому `GPIO4` мигает только с
  внешним светодиодом (пин → 220–330 Ом → светодиод → GND).

## Подключение

| Что | STM32F103C8T6 | ESP32 WROOM-32 |
| --- | --- | --- |
| RS-485 `DI` (TX) | `PA9` (USART1_TX) | `GPIO17` (UART2_TX) |
| RS-485 `RO` (RX) | `PA10` (USART1_RX, 5V-tolerant) | `GPIO16`, **только через сдвиг уровня** |
| RS-485 `DE` | не назначен | не назначен |
| Светодиод | `PB12` | `GPIO4` |
| Кнопки | `PB0`, `PB1` | — |
| Отладка | `PA13` / `PA14` (SWD) | UART0 через USB |

Трансиверы — модули на MAX485 (5 В). `DI` и `DE` у MAX485 TTL-совместимые (`VIH` = 2.0 В),
поэтому 3.3 В с GPIO их драйвит напрямую; `RO` тянется к 5 В, поэтому на ESP32 без сдвига
уровня нельзя. Терминаторы 120 Ом — только на двух концах шины, bias — только на одном узле
(мастер).

Схема включения светодиода: пин → резистор 220–330 Ом → светодиод → GND.

По питанию: обе платы от 5 В, каждая через свой стабилизатор. ESP32 на старте WiFi потребляет до 500 мА, питать её от пина 3.3 В STM32 нельзя. Земля общая — без неё RS-485 не работает.

## Документация

`ARCHITECTURE.md` — появится вместе с протоколом: карта регистров Modbus, обработка ошибок, диаграмма состояний.

## Лицензия

AGPL-3.0, полный текст в [LICENSE](LICENSE).
