#include "collision.hpp"
#include <algorithm>
#include <cmath>

namespace sandstorm {
void separate(std::vector<Unit>& units) {
    for (unsigned i = 0; i < units.size(); ++i) {
        auto& a = units[i];
        for (unsigned j = i + 1; j < units.size(); ++j) {
            auto& b = units[j];
            if (a.flying != b.flying) continue;
            const double minimum = a.radius + b.radius - 2.0;
            const double dx = b.x - a.x, dy = b.y - a.y;
            const double squared = dx * dx + dy * dy;
            if (squared > minimum * minimum || squared < 0.0001) continue;
            const double distance = std::sqrt(squared);
            const double push = (minimum - distance) * 0.5;
            const double nx = dx / distance, ny = dy / distance;
            a.x -= nx * push; a.y -= ny * push;
            b.x += nx * push; b.y += ny * push;
        }
    }
    for (auto& u : units) {
        u.x = std::clamp(u.x, 16.0, kWorldWidth - 16.0);
        u.y = std::clamp(u.y, 16.0, kWorldHeight - 16.0);
    }
}
}
