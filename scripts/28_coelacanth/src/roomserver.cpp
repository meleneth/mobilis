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

struct Session {
    Peer peer;
    Clock::time_point last_seen;
    bool active = false;
};

int main() {
    try {
        install_signals();
        const auto name = required_env("ROOM_NAME");
        const auto world = env_peer("WORLD_HOST", "WORLD_PORT");
        UdpSocket socket(env_port("PORT"));
        sml::sm<fsm::Registration> registration;
        std::map<std::string, Session> sessions;
        auto last_confirmation = Clock::now();
        auto next_registration = last_confirmation;
        unsigned long long ticks = 0;
        while (running()) {
            const auto now = Clock::now();
            if (now - last_confirmation >= 5s)
                registration.process_event(fsm::event_expired{});
            if (now >= next_registration) {
                send_message(socket, world, RegisterRoom{name});
                next_registration = now + 1s;
            }
            for (auto it = sessions.begin(); it != sessions.end();) {
                if (now - it->second.last_seen >= 5s) it = sessions.erase(it);
                else ++it;
            }
            const auto packet = receive_message(socket, 100ms);
            if (!packet) continue;
            const auto& peer = packet->sender;
            const auto& message = packet->message;
            if (const auto* confirmation = std::get_if<Registered>(&message);
                confirmation && peer == world && confirmation->name == name) {
                const bool was_registered = registration.is(sml::state<fsm::state_registered>);
                registration.process_event(fsm::event_confirmed{});
                last_confirmation = Clock::now();
                if (!was_registered) std::cout << name << " registered" << std::endl;
                continue;
            }
            const bool registered = registration.is(sml::state<fsm::state_registered>);
            if (!registered) sessions.clear();
            if (std::holds_alternative<ReadinessQuery>(message)) {
                send_message(socket, peer, registered ? Message{Ready{}} : Message{NotReady{}});
                continue;
            }
            if (!registered) continue;
            if (std::holds_alternative<Tick>(message)) {
                ++ticks;
                std::cout << "room tick " << ticks << std::endl;
                send_message(socket, peer, TickAcknowledged{});
                continue;
            }
            if (const auto* login = std::get_if<Login>(&message)) {
                auto it = sessions.find(login->username);
                if (it == sessions.end()) {
                    if (sessions.size() >= 128) continue;
                    it = sessions.emplace(login->username, Session{peer, Clock::now()}).first;
                    std::cout << login->username << " admitted" << std::endl;
                }
                if (!(it->second.peer == peer)) continue;
                it->second.last_seen = Clock::now();
                send_message(socket, peer, Admitted{login->username});
            } else if (const auto* heartbeat = std::get_if<Heartbeat>(&message)) {
                const auto it = sessions.find(heartbeat->identity);
                if (it == sessions.end() || !(it->second.peer == peer)) continue;
                it->second.last_seen = Clock::now();
                if (!it->second.active) {
                    it->second.active = true;
                    std::cout << heartbeat->identity << " active" << std::endl;
                }
                send_message(socket, peer, Acknowledged{heartbeat->identity});
            }
        }
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
