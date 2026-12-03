#pragma once

#include <cstdint>

/**
 * @file
 * @brief GPIO interface.
 *
 * This header contains no MCU registers and no MCU headers: only types and
 * function declarations. It is the contract between device logic and the
 * driver implementation for a specific MCU family.
 */

namespace stm32::drv::gpio {

/**
 * @brief Port letter.
 */
enum class Port : std::uint8_t { a, b, c, d };

/**
 * @brief Pin identifier: port letter and pin number.
 */
struct Pin {
    Port port;
    std::uint8_t num; /**< Pin number within the port, 0..15. */
};

/**
 * @brief Pin operating mode.
 *
 * Pull-up and pull-down are separate modes rather than a separate call: the
 * direction of the internal resistor is part of the pin configuration.
 */
enum class PinMode : std::uint8_t {
    input_analog,         /**< Analog input, used by the ADC. */
    input_floating,       /**< High impedance input; reset state of every pin. */
    input_pull_up,        /**< Input with internal pull-up resistor. */
    input_pull_down,      /**< Input with internal pull-down resistor. */
    output_push_pull,     /**< Drives both levels. */
    output_open_drain,    /**< Drives low only; requires an external pull-up. */
    alternate_push_pull,  /**< Peripheral function, push-pull (UART TX, SPI). */
    alternate_open_drain, /**< Peripheral function, open-drain (I2C). */
};

/**
 * @brief Slew rate and maximum output speed.
 * @note Ignored for input modes.
 */
enum class PinSpeed : std::uint8_t {
    low,    /**< Slowest edges, lowest noise. Sufficient for LEDs and buttons. */
    medium, /**< Intermediate setting. */
    high,   /**< Required for fast serial interfaces. */
};

/**
 * @brief Applies mode and speed to a pin.
 * @param pin Pin to configure.
 * @param mode Operating mode.
 * @param speed Output speed; ignored for input modes.
 * @note Enables the port clock as part of the call.
 */
void configure(Pin pin, PinMode mode, PinSpeed speed = PinSpeed::low);

/**
 * @brief Sets the output level of the pin.
 * @param on true drives the pin high, false drives it low.
 */
void set(Pin pin, bool on);

/**
 * @brief Inverts the output level of the pin.
 * @note Not atomic: read-modify-write on ODR.
 */
void toggle(Pin pin);

/**
 * @brief Returns the current input level of the pin.
 */
bool read(Pin pin);

} // namespace stm32::drv::gpio
