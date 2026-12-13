#include "runtime.hpp"

#include <chrono>
#include <exception>
#include <iostream>
#include <map>

using namespace coelacanth;
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

struct WorldLease {
    Peer peer;
    Clock::time_point last_seen;
};

int main() {
    try {
        install_signals();
        UdpSocket socket(env_port("PORT"));
        std::map<std::string, WorldLease> worlds;
        while (running()) {
            const auto now = Clock::now();
            for (auto it = worlds.begin(); it != worlds.end();) {
                if (now - it->second.last_seen >= 5s) {
                    std::cout << it->first << " expired" << std::endl;
                    it = worlds.erase(it);
                } else ++it;
            }
            const auto packet = receive_message(socket, 100ms);
            if (!packet) continue;
            const auto& peer = packet->sender;
            const auto& message = packet->message;
            if (std::holds_alternative<ReadinessQuery>(message)) {
                // Root readiness must not depend on downstream registrations.
                send_message(socket, peer, Ready{});
                continue;
            }
            if (const auto* world = std::get_if<RegisterWorld>(&message)) {
                auto it = worlds.find(world->name);
                if (it == worlds.end()) {
                    if (worlds.size() >= 128) continue;
                    it = worlds.emplace(world->name, WorldLease{peer, Clock::now()}).first;
                    std::cout << world->name << " registered" << std::endl;
                }
                if (!(it->second.peer == peer)) continue;
                it->second.last_seen = Clock::now();
                send_message(socket, peer, Registered{world->name});
            }
        }
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
