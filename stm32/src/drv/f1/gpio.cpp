#include "drv/gpio.hpp"

#include <stm32f1xx.h>

/**
 * @file
 * @brief GPIO driver implementation for STM32F1 (STM32F103C8T6).
 *
 * A pin is configured by a four-bit field: pins 0..7 are held in CRL, pins
 * 8..15 in CRH. The field consists of CNF (bits 3..2, operating mode) and
 * MODE (bits 1..0, direction and maximum output speed).
 *
 * Reference values of the field:
 *   0x0 analog input        CNF = 00, MODE = 00
 *   0x4 floating input      CNF = 01, MODE = 00
 *   0x8 input with resistor CNF = 10, MODE = 00, direction set by ODR
 *   0x2 push-pull output    CNF = 00, MODE = 10 (2 MHz)
 */

namespace stm32::drv::gpio {
namespace {

/**
 * @brief Returns the GPIO register block of the given port.
 * @note Not constexpr: the address is produced by casting an integer to a
 *       pointer, which is not allowed in a constant expression.
 */
inline GPIO_TypeDef* regs(Port port) {
    switch (port) {
        case Port::a: return GPIOA;
        case Port::b: return GPIOB;
        case Port::c: return GPIOC;
        case Port::d: return GPIOD;
    }
    return nullptr;
}

/**
 * @brief Returns the RCC_APB2ENR bit that enables the clock of the given port.
 */
constexpr std::uint32_t clock_bit(Port port) {
    switch (port) {
        case Port::a: return RCC_APB2ENR_IOPAEN;
        case Port::b: return RCC_APB2ENR_IOPBEN;
        case Port::c: return RCC_APB2ENR_IOPCEN;
        case Port::d: return RCC_APB2ENR_IOPDEN;
    }
    return 0u;
}

/**
 * @brief Enables the peripheral clock of the given port.
 * @param port Port whose clock is enabled.
 * @note Must be called before any access to the GPIO registers. Registers of a
 *       disabled peripheral do not respond: writes are discarded and reads
 *       return zero, without reporting an error.
 */
void enable_clock(Port port) {
    RCC->APB2ENR |= clock_bit(port);
    // Read-back after write: the clock is enabled after a short delay, and the
    // immediately following access to GPIOx may otherwise be lost.
    (void)RCC->APB2ENR;
}

/**
 * @brief Returns the CNF field value (bits 3..2 of the pin field) for a mode.
 * @param mode Operating mode.
 * @return Value 0..3, to be placed in bits 3..2.
 * @note Literals are binary on purpose. A decimal 10 is not a CNF value: it
 *       occupies four bits and corrupts the neighbouring MODE field.
 */
constexpr std::uint32_t cnf_bits(PinMode mode) {
    switch (mode) {
        case PinMode::input_analog: return 0b00u;
        case PinMode::input_floating: return 0b01u;
        case PinMode::input_pull_up:
        case PinMode::input_pull_down: return 0b10u;
        case PinMode::output_push_pull: return 0b00u;
        case PinMode::output_open_drain: return 0b01u;
        case PinMode::alternate_push_pull: return 0b10u;
        case PinMode::alternate_open_drain: return 0b11u;
    }
    return 0b00u;
}

/**
 * @brief Returns the MODE field value (bits 1..0 of the pin field) for a speed.
 * @param speed Requested output speed.
 * @return Value 1..3, to be placed in bits 1..0.
 * @note MODE encoding is not monotonic on STM32F1: 10b = 2 MHz, 01b = 10 MHz,
 *       11b = 50 MHz.
 */
constexpr std::uint32_t mode_bits(PinSpeed speed) {
    switch (speed) {
        case PinSpeed::low: return 0b10u;
        case PinSpeed::medium: return 0b01u;
        case PinSpeed::high: return 0b11u;
    }
    return 0b10u;
}

/**
 * @brief Returns true if the MODE field applies to this mode.
 *
 * Input modes use MODE = 00; output and alternate-function modes use MODE to
 * select the slew rate.
 */
constexpr bool drives_pin(PinMode mode) {
    switch (mode) {
        case PinMode::input_analog:
        case PinMode::input_floating:
        case PinMode::input_pull_up:
        case PinMode::input_pull_down: return false;
        case PinMode::output_push_pull:
        case PinMode::output_open_drain:
        case PinMode::alternate_push_pull:
        case PinMode::alternate_open_drain: return true;
    }
    return false;
}

/**
 * @brief Writes a four-bit configuration value into the CRL/CRH field of a pin.
 * @param pin Pin to configure.
 * @param value Field value: CNF in bits 3..2, MODE in bits 1..0.
 * @note The target field is cleared before the new value is written. Other
 *       fields of the same register are not modified.
 */
void write_field(Pin pin, std::uint32_t value) {
    auto* const port = regs(pin.port);
    volatile std::uint32_t* reg = (pin.num < 8u) ? &port->CRL : &port->CRH;
    const std::uint32_t shift = (pin.num % 8u) * 4u;

    const std::uint32_t mask = 0xFu << shift;
    *reg = (*reg & ~mask) | (value << shift);
}

} // namespace

void configure(Pin pin, PinMode mode, PinSpeed speed) {
    enable_clock(pin.port);

    std::uint32_t value = cnf_bits(mode) << 2u;
    if (drives_pin(mode)) {
        value |= mode_bits(speed);
    }
    write_field(pin, value);

    // For input modes the resistor direction is selected by the output data
    // register, not by CRL/CRH: ODR = 1 pulls up, ODR = 0 pulls down.
    if (mode == PinMode::input_pull_up) {
        set(pin, true);
    } else if (mode == PinMode::input_pull_down) {
        set(pin, false);
    }
}

void set(Pin pin, bool on) {
    auto* const port = regs(pin.port);
    port->BSRR = on ? (1u << pin.num) : (1u << (pin.num + 16u));
}

void toggle(Pin pin) {
    regs(pin.port)->ODR ^= 1u << pin.num;
}

bool read(Pin pin) {
    return (regs(pin.port)->IDR & (1u << pin.num)) != 0u;
}

} // namespace stm32::drv::gpio
