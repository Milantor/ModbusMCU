/**
 * @file
 * @brief Entry point of the ESP32 gateway firmware.
 *
 * This board is the network side of the device: it talks Modbus RTU over RS-485
 * to the STM32 nodes and publishes the result over WiFi and MQTT. At step 0.2 it
 * only blinks the LED, which is what proves the chain toolchain -> board support
 * package -> flash -> running FreeRTOS task.
 */
#include <driver/gpio.h>
#include <esp_err.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>

namespace {

/// @brief On-board LED of the devkit; the only pin this step touches.
constexpr gpio_num_t kLedPin = GPIO_NUM_4;

/// @brief Half period of the blink, milliseconds.
constexpr int kLedPeriodMs = 500;

}  // namespace

/**
 * @brief Blinks the LED forever.
 *
 * app_main runs as a FreeRTOS task, so returning from it would be allowed, but
 * an endless loop is what the firmware is meant to do: the task never finishes.
 * vTaskDelay yields to the idle task instead of spinning, which keeps the
 * watchdog happy and the power draw honest.
 */
extern "C" void app_main() {
    const gpio_config_t io_config = {
        .pin_bit_mask = 1ULL << kLedPin,
        .mode = GPIO_MODE_OUTPUT,
        .pull_up_en = GPIO_PULLUP_DISABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    ESP_ERROR_CHECK(gpio_config(&io_config));

    while (true) {
        gpio_set_level(kLedPin, 1);
        vTaskDelay(pdMS_TO_TICKS(kLedPeriodMs));
        gpio_set_level(kLedPin, 0);
        vTaskDelay(pdMS_TO_TICKS(kLedPeriodMs));
    }
}
