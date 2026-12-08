#include "collision.hpp"
#include <cerrno>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <locale>
#include <sstream>

namespace sandstorm {
namespace {
bool number(const char*& cursor, double& output) {
    // JS emits only decimal/exponent numbers; reject whitespace and other strtod extensions.
    if (!((*cursor >= '0' && *cursor <= '9') || *cursor == '-')) return false;
    char* end = nullptr;
    errno = 0;
    output = std::strtod(cursor, &end);
    if (end == cursor || errno == ERANGE || !std::isfinite(output)) return false;
    cursor = end;
    return true;
}
}
std::string separate_packed(const std::string& input) {
    if (input.size() > 65536) return {};
    std::vector<Unit> units;
    const char* p = input.c_str();
    while (*p) {
        if (units.size() >= kMaxUnits) return {};
        double x, y, radius, layer;
        if (!number(p,x) || *p++ != ',' || !number(p,y) || *p++ != ',' ||
            !number(p,radius) || *p++ != ',' || !number(p,layer)) return {};
        if (std::abs(x) > 1e6 || std::abs(y) > 1e6 || radius < 1 || radius > 128 || (layer != 0 && layer != 1)) return {};
        units.push_back({x,y,radius,layer == 1});
        if (*p == ';') { ++p; if (!*p) return {}; }
        else if (*p) return {};
    }
    separate(units);
    std::ostringstream out;
    out.imbue(std::locale::classic());
    out << std::setprecision(17) << '[';
    for (unsigned i=0;i<units.size();++i) {
        if (i) out << ',';
        out << '[' << units[i].x << ',' << units[i].y << ']';
    }
    out << ']';
    return out.str();
}
}
