#include "collision.hpp"
#include <iostream>
int main() {
    std::string line;
    while (std::getline(std::cin,line)) std::cout << sandstorm::separate_packed(line) << '\n';
}
