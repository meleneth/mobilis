#include "runtime.hpp"
#include "registration_machine.hpp"

#include <chrono>
#include <exception>
#include <iostream>
#include <map>

using namespace coelacanth;
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;
namespace fsm = Registration_fsm;
namespace sml = boost::sml;

struct RoomLease {
    Peer peer;
    Clock::time_point last_seen;
};

int main() {
    try {
        install_signals();
        const auto name = required_env("WORLD_NAME");
        const auto dispatch = env_peer("DISPATCH_HOST", "DISPATCH_PORT");
        UdpSocket socket(env_port("PORT"));
        sml::sm<fsm::Registration> registration;
        std::map<std::string, RoomLease> rooms;
        auto last_confirmation = Clock::now();
        auto next_registration = last_confirmation;
        while (running()) {
            const auto now = Clock::now();
            if (now - last_confirmation >= 5s)
                registration.process_event(fsm::event_expired{});
            if (!registration.is(sml::state<fsm::state_registered>)) rooms.clear();
            if (now >= next_registration) {
                send_message(socket, dispatch, RegisterWorld{name});
                next_registration = now + 1s;
            }
            for (auto it = rooms.begin(); it != rooms.end();) {
                if (now - it->second.last_seen >= 5s) it = rooms.erase(it);
                else ++it;
            }
            const auto packet = receive_message(socket, 100ms);
            if (!packet) continue;
            const auto& peer = packet->sender;
            const auto& message = packet->message;
            if (const auto* confirmation = std::get_if<Registered>(&message);
                confirmation && peer == dispatch && confirmation->name == name) {
                const bool was_registered = registration.is(sml::state<fsm::state_registered>);
                registration.process_event(fsm::event_confirmed{});
                last_confirmation = Clock::now();
                if (!was_registered) std::cout << name << " registered" << std::endl;
                continue;
            }
            const bool registered = registration.is(sml::state<fsm::state_registered>);
            if (std::holds_alternative<ReadinessQuery>(message)) {
                send_message(socket, peer, registered && !rooms.empty() ? Message{Ready{}} : Message{NotReady{}});
                continue;
            }
            if (!registered) continue;
            if (const auto* room = std::get_if<RegisterRoom>(&message)) {
                auto it = rooms.find(room->name);
                if (it == rooms.end()) {
                    if (rooms.size() >= 128) continue;
                    it = rooms.emplace(room->name, RoomLease{peer, Clock::now()}).first;
                    std::cout << room->name << " registered" << std::endl;
                }
                if (!(it->second.peer == peer)) continue;
                it->second.last_seen = Clock::now();
                send_message(socket, peer, Registered{room->name});
            }
        }
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
