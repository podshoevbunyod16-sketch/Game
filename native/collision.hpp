#pragma once
#include <string>
#include <vector>

namespace sandstorm {
constexpr unsigned kMaxUnits = 256;
constexpr double kWorldWidth = 3200.0;
constexpr double kWorldHeight = 2560.0;
struct Unit { double x; double y; double radius; bool flying; };
// Same pair ordering and bounds as the browser fallback. No global mutable state.
void separate(std::vector<Unit>& units);
// Bounded wire protocol for the Android bridge. Invalid input returns an empty string.
std::string separate_packed(const std::string& input);
}
