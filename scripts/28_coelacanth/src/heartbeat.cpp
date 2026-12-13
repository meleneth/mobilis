#include "runtime.hpp"

#include <chrono>
#include <exception>
#include <iostream>
#include <cstdio>
#include <fstream>
#include <thread>

using namespace coelacanth;
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

int main() {
    try {
        install_signals();
        const auto room = env_peer("ROOM_HOST", "ROOM_PORT");
        UdpSocket socket;
        std::remove("/tmp/coelacanth-ready");
        auto next_tick = Clock::now();
        auto last_ack = next_tick;
        while (running()) {
            const auto now = Clock::now();
            if (now - last_ack >= 5s) std::remove("/tmp/coelacanth-ready");
            if (now >= next_tick) {
                send_message(socket, room, Tick{});
                next_tick = now + 1s;
            }
            const auto packet = receive_message(socket, 100ms);
            if (packet && packet->sender == room &&
                std::holds_alternative<TickAcknowledged>(packet->message)) {
                last_ack = Clock::now();
                std::ofstream("/tmp/coelacanth-ready") << "ready\n";
                std::cout << "tick acknowledged" << std::endl;
            }
        }
        std::remove("/tmp/coelacanth-ready");
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
