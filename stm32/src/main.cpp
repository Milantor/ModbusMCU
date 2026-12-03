#include "arch/delay.hpp"
#include "bsp/board.hpp"
#include "drv/gpio.hpp"

/**
 * @file
 * @brief Firmware entry point: periodic toggle of the board LED.
 *
 * Bring-up firmware for step 0.1. The only goal is to prove the chain
 * clang -> startup code -> linker script -> GPIO driver -> flash on real
 * hardware. There is no clock tree setup and no interrupts yet: the core runs
 * from HSI at 8 MHz, SystemInit() only relocates the vector table.
 */

namespace {

/**
 * @brief Configures the LED pin as a push-pull output and drives it low.
 * @note configure() enables the port clock as part of the call, and writes to a
 *       clock-gated GPIO are discarded silently, without a bus error. That is
 *       why the level is set after the pin is configured and not before.
 * @note The explicit low level documents the intent and covers a warm start
 *       (debugger attach without a system reset), where ODR may still hold the
 *       value left by the previous firmware. A real reset leaves ODR at 0.
 */
void init_board() {
    stm32::drv::gpio::configure(stm32::bsp::board::led,
                                stm32::drv::gpio::PinMode::output_push_pull);
    stm32::drv::gpio::set(stm32::bsp::board::led, false);
}

} // namespace

/**
 * @brief Firmware entry point.
 * @return Never returns: the CMSIS startup code has nothing to return to.
 * @note C linkage is mandatory here. The build uses -ffreestanding, and in a
 *       freestanding environment clang does not treat main as the program entry
 *       point: the name is mangled to _Z4mainv, the startup code keeps calling
 *       the plain main, and the link fails with "undefined reference to main".
 */
extern "C" int main() {
    init_board();

    // The loop never exits: the startup code has nothing to return to, and
    // -ffreestanding removes the implicit "return 0" for main.
    for (;;) {
        stm32::drv::gpio::toggle(stm32::bsp::board::led);
        stm32::arch::delay_ms(stm32::bsp::board::led_period_ms);
    }
}
