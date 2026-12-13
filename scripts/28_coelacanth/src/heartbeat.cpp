#include "runtime.hpp"

#include <chrono>
#include <exception>
#include <iostream>
#include <thread>

using namespace coelacanth;
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

int main() {
    try {
        install_signals();
        const auto room = env_peer("ROOM_HOST", "ROOM_PORT");
        UdpSocket socket;
        auto next_tick = Clock::now();
        while (running()) {
            const auto now = Clock::now();
            if (now >= next_tick) {
                send_message(socket, room, Tick{});
                next_tick = now + 1s;
            }
            const auto packet = receive_message(socket, 100ms);
            if (packet && packet->sender == room &&
                std::holds_alternative<TickAcknowledged>(packet->message)) {
                std::cout << "tick acknowledged" << std::endl;
            }
        }
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
