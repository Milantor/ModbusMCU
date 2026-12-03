#pragma once

/**
 * @file
 * @brief Single entry point for the board configuration.
 *
 * Design rationale: this is the only file in the project that names the board.
 * Every other file includes this header and never the concrete board header, so
 * supporting a second board stays a one-file change: an #if on a build
 * definition here, and no other file in the tree knows about it.
 */

#include "bsp/boards/bluepill_f103c8.hpp"

// Board contract: every board must define the names below with these types.
// Compliance is checked by the compiler, not by the hardware and not by comments.
namespace stm32::bsp::board::detail {

static_assert(hse_hz > 0u, "board: hse_hz must be non-zero");
static_assert(led.num < 16u, "board: led.num must be in range 0..15");
static_assert(led_period_ms > 0u, "board: led_period_ms must be non-zero");

} // namespace stm32::bsp::board::detail
