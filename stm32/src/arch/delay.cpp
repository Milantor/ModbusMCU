#include "arch/delay.hpp"

#include <stm32f1xx.h>

/**
 * @file
 * @brief SysTick-based blocking delay for STM32F1.
 *
 * SysTick is a 24-bit down counter inside the Cortex-M3 core. With
 * CTRL.CLKSOURCE = 1 it counts at the processor clock, loads LOAD, counts down
 * to 0, reloads and sets CTRL.COUNTFLAG. Polling COUNTFLAG gives a delay with
 * an accuracy of one core clock period and needs no interrupt: no handler, no
 * vector table entry, no conflict with a future millis() built on the same
 * timer.
 *
 * @note LOAD is 24 bits wide, so one period is limited to 0xFFFFFF clocks:
 *       about 233 ms at 72 MHz and about 2 s at 8 MHz. Longer intervals are
 *       built from several one-millisecond periods.
 */

namespace stm32::arch {
namespace {

/**
 * @brief Returns the number of processor clocks in one millisecond.
 * @note Computed from SystemCoreClock at run time, so a clock tree change is
 *       picked up automatically as long as SystemCoreClock is updated.
 */
std::uint32_t ticks_per_ms() {
    return SystemCoreClock / 1000u;
}

/**
 * @brief Blocks for exactly @p ticks processor clocks.
 * @param ticks Number of clocks to wait, valid range 1..0xFFFFFF.
 * @note Reads of CTRL clear COUNTFLAG, so it must be read once per period.
 * @note The timer is left disabled on return, so the next call starts from a
 *       known state.
 */
void wait_ticks(std::uint32_t ticks) {
    // The counter counts down to zero inclusive, so one period is LOAD + 1 clocks.
    SysTick->LOAD = ticks - 1u;
    // Writing VAL also clears COUNTFLAG; without it the first period would be
    // shorter by the current counter value.
    SysTick->VAL = 0u;
    // Processor clock, no interrupt: the completion flag is polled below.
    SysTick->CTRL = SysTick_CTRL_CLKSOURCE_Msk | SysTick_CTRL_ENABLE_Msk;

    // Reading CTRL clears COUNTFLAG, so the flag is tested on its own bit.
    while ((SysTick->CTRL & SysTick_CTRL_COUNTFLAG_Msk) == 0u) {
    }

    // Leave the timer stopped: the next period must start from a known state.
    SysTick->CTRL = 0u;
}

} // namespace

void delay_ms(std::uint32_t ms) {
    // One period covers one millisecond: ticks_per_ms() is 8000 at 8 MHz and
    // 72000 at 72 MHz, both far below the 24-bit reload limit of 0xFFFFFF.
    const std::uint32_t ticks = ticks_per_ms();
    for (std::uint32_t i = 0u; i < ms; ++i) {
        wait_ticks(ticks);
    }
}

} // namespace stm32::arch