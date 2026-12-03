#pragma once

#include <cstdint>

/**
 * @file
 * @brief Blocking delays based on the SysTick system timer.
 *
 * The interface contains no MCU headers: the timer registers are used only by
 * the implementation. Delays are busy-wait, so nothing else runs while they are
 * active; this is bring-up code, not a scheduler.
 */

namespace stm32::arch {

/**
 * @brief Blocks the caller for the requested number of milliseconds.
 * @param ms Delay length in milliseconds; 0 returns immediately.
 * @note Resolution and accuracy are derived from SystemCoreClock, not from F_CPU.
 *       If SystemCoreClock does not match the real core frequency (for example,
 *       a clock tree change without SystemCoreClockUpdate()), the delay scales
 *       by the same factor and no error is reported.
 */
void delay_ms(std::uint32_t ms);

} // namespace stm32::arch
