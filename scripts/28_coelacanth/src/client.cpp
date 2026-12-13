#include "runtime.hpp"
#include "client_machine.hpp"
#include <chrono>
#include <exception>
#include <iostream>
#include <cstdio>
#include <fstream>

using namespace coelacanth;
using namespace std::chrono_literals;
namespace fsm = Client_fsm;
namespace sml = boost::sml;

int main() {
    try {
        install_signals();
        const auto username = required_env("PLAYER_NAME");
        const auto room = env_peer("ROOM_HOST", "ROOM_PORT");
        UdpSocket socket;
        std::remove("/tmp/coelacanth-ready");
        unsigned attempts = 0;
        sml::sm<fsm::Client> machine{attempts};
        using Clock = std::chrono::steady_clock;
        auto last_reply = Clock::now();
        auto next_send = last_reply;
        while (running()) {
            const auto now = Clock::now();
            if (!machine.is(sml::state<fsm::state_disconnected>) && now - last_reply >= 5s) {
                machine.process_event(fsm::event_expired{});
                std::remove("/tmp/coelacanth-ready");
                std::cout << username << " disconnected" << std::endl;
            }
            if (now >= next_send) {
                if (machine.is(sml::state<fsm::state_disconnected>)) last_reply = now;
                if (machine.is(sml::state<fsm::state_disconnected>) ||
                    machine.is(sml::state<fsm::state_awaiting_admission>)) {
                    machine.process_event(fsm::event_start{});
                    send_message(socket, room, Login{username});
                } else {
                    send_message(socket, room, Heartbeat{username});
                }
                next_send = now + 1s;
            }
            const auto packet = receive_message(socket, 100ms);
            if (!packet || !(packet->sender == room)) continue;
            if (const auto* admitted = std::get_if<Admitted>(&packet->message);
                admitted && admitted->username == username) {
                if (machine.process_event(fsm::event_accepted{})) {
                    last_reply = Clock::now();
                    next_send = last_reply;
                    std::cout << username << " admitted" << std::endl;
                }
            }
            if (const auto* ack = std::get_if<Acknowledged>(&packet->message);
                ack && ack->identity == username) {
                const bool already_active = machine.is(sml::state<fsm::state_active>);
                if (machine.process_event(fsm::event_acknowledged{})) {
                    last_reply = Clock::now();
                    std::ofstream("/tmp/coelacanth-ready") << "ready\n";
                    if (!already_active) std::cout << username << " active" << std::endl;
                }
            }
        }
        std::remove("/tmp/coelacanth-ready");
        return 0;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
