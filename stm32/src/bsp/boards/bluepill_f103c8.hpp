#pragma once

#include <cstdint>

#include "drv/gpio.hpp"

/**
 * @file
 * @brief Facts about the Blue Pill board (STM32F103C8T6, clone).
 *
 * This file holds board facts only: what is wired where and what the board runs
 * on. No logic. Names and types are fixed by the contract in bsp/board.hpp, so a
 * missing or mistyped constant fails at compile time instead of on hardware.
 */

namespace stm32::bsp::board {

/**
 * @brief HSE crystal frequency, in Hz.
 * @note Read off the crystal marking (8.000). Not used yet: clock setup is a
 *       separate step before UART, and after reset the core runs from HSI/8.
 */
inline constexpr std::uint32_t hse_hz = 8'000'000u;

/**
 * @brief Status LED of this board.
 * @note Wired as pin -> 220..330 Ohm -> LED -> GND, so ODR = 1 lights it.
 *       PB12 is not shared with the JTAG/SWD pins (unlike PA15/PB3/PB4), which
 *       keeps the debug port usable while the LED blinks.
 */
inline constexpr drv::gpio::Pin led{drv::gpio::Port::b, 12};

/**
 * @brief Blink period, in ms. 500 gives one full on/off cycle per second.
 */
inline constexpr std::uint32_t led_period_ms = 500u;

} // namespace stm32::bsp::board
